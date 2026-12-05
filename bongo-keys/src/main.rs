//! bongo-keys: what Caelestia's bongo cat (services/Bongo.qml) needs to know about your typing,
//! and nothing more. It reads every keyboard under /dev/input (so the user has to be in the
//! `input` group) and prints, on stdout:
//!
//! - `k` for every key press (not repeats): the cat swaps paws on any key;
//! - `w <n>` whenever the typing speed changes, n in words per minute.
//!
//! Which key was pressed never leaves this process. The speed is the typing-test measure: net
//! characters (letters, digits, punctuation, Space, Tab and Enter, minus one per Backspace) over
//! five per word, divided by the time spent typing in the last 30 seconds, where a pause between
//! two characters counts for at most 2 seconds. Keys pressed while Ctrl, Alt or Super is held are
//! shortcuts, not typing, and don't count. Shift doesn't count either way. Five seconds after the
//! last character the speed goes back to 0.

use evdev::{Device, EventType, InputEventKind, Key};
use std::collections::{HashSet, VecDeque};
use std::io::{self, Write};
use std::path::PathBuf;
use std::sync::mpsc::{self, RecvTimeoutError, Sender};
use std::thread;
use std::time::{Duration, Instant};

const WINDOW: Duration = Duration::from_secs(30);
const MAX_GAP: Duration = Duration::from_secs(2);
const IDLE: Duration = Duration::from_secs(5);
const MIN_ACTIVE: Duration = Duration::from_secs(2);
const RESCAN: Duration = Duration::from_secs(5);

/// What a device thread reports: only the classification, never the key.
enum Event {
    Press { typed: i32, shortcut_mod: bool },
    Release { shortcut_mod: bool },
    Gone(PathBuf),
}

/// +1 for a key that types a character, -1 for Backspace, 0 for anything else.
fn typed(key: Key) -> i32 {
    match key.code() {
        14 => -1, // Backspace
        2..=13    // 1 … =
        | 15..=28 // Tab, Q … ], Enter
        | 30..=41 // A … `
        | 43..=53 // \ Z … /
        | 55      // keypad *
        | 57      // Space
        | 71..=83 // keypad digits, - + .
        | 96      // keypad Enter
        | 98 => 1, // keypad /
        _ => 0,
    }
}

/// Ctrl, Alt and Super: keys pressed while one is held are shortcuts.
fn is_shortcut_mod(key: Key) -> bool {
    matches!(
        key,
        Key::KEY_LEFTCTRL
            | Key::KEY_RIGHTCTRL
            | Key::KEY_LEFTALT
            | Key::KEY_RIGHTALT
            | Key::KEY_LEFTMETA
            | Key::KEY_RIGHTMETA
    )
}

fn is_keyboard(dev: &Device) -> bool {
    dev.supported_keys()
        .map_or(false, |k| k.contains(Key::KEY_A) && k.contains(Key::KEY_SPACE))
}

fn watch(path: PathBuf, mut dev: Device, tx: Sender<Event>) {
    loop {
        let events = match dev.fetch_events() {
            Ok(events) => events,
            Err(_) => {
                let _ = tx.send(Event::Gone(path));
                return;
            }
        };
        for ev in events {
            if ev.event_type() != EventType::KEY {
                continue;
            }
            let InputEventKind::Key(key) = ev.kind() else { continue };
            let shortcut_mod = is_shortcut_mod(key);
            let sent = match ev.value() {
                1 => tx.send(Event::Press { typed: typed(key), shortcut_mod }),
                0 => tx.send(Event::Release { shortcut_mod }),
                _ => Ok(()), // 2: auto-repeat
            };
            if sent.is_err() {
                return;
            }
        }
    }
}

/// Open the keyboards not watched yet.
fn scan(watched: &mut HashSet<PathBuf>, tx: &Sender<Event>) {
    for (path, dev) in evdev::enumerate() {
        if watched.contains(&path) || !is_keyboard(&dev) {
            continue;
        }
        watched.insert(path.clone());
        let tx = tx.clone();
        thread::spawn(move || watch(path, dev, tx));
    }
}

/// Typing speed from the recent characters (time, +1 or -1).
fn wpm(chars: &VecDeque<(Instant, i32)>, now: Instant) -> u32 {
    let Some(&(last, _)) = chars.back() else { return 0 };
    if now.duration_since(last) > IDLE {
        return 0;
    }
    let net: i32 = chars.iter().map(|&(_, d)| d).sum();
    if net <= 0 {
        return 0;
    }
    let mut active = Duration::ZERO;
    for pair in chars.iter().collect::<Vec<_>>().windows(2) {
        active += pair[1].0.duration_since(pair[0].0).min(MAX_GAP);
    }
    let minutes = active.max(MIN_ACTIVE).as_secs_f64() / 60.0;
    (net as f64 / 5.0 / minutes).round() as u32
}

fn main() {
    let (tx, rx) = mpsc::channel();
    let mut watched = HashSet::new();
    scan(&mut watched, &tx);
    if watched.is_empty() {
        eprintln!("bongo-keys: no keyboard readable under /dev/input (is the user in the input group?)");
    }

    let mut out = io::stdout().lock();
    let mut mods_down: u32 = 0;
    let mut chars: VecDeque<(Instant, i32)> = VecDeque::new();
    let mut shown = 0;
    let mut last_scan = Instant::now();

    loop {
        match rx.recv_timeout(Duration::from_millis(500)) {
            Ok(Event::Press { typed, shortcut_mod }) => {
                if shortcut_mod {
                    mods_down += 1;
                } else if typed != 0 && mods_down == 0 {
                    chars.push_back((Instant::now(), typed));
                }
                if writeln!(out, "k").and_then(|_| out.flush()).is_err() {
                    return; // the shell is gone
                }
            }
            Ok(Event::Release { shortcut_mod }) => {
                if shortcut_mod {
                    mods_down = mods_down.saturating_sub(1);
                }
            }
            Ok(Event::Gone(path)) => {
                watched.remove(&path);
            }
            Err(RecvTimeoutError::Timeout) => {}
            Err(RecvTimeoutError::Disconnected) => return,
        }

        let now = Instant::now();
        while chars.front().is_some_and(|&(t, _)| now.duration_since(t) > WINDOW) {
            chars.pop_front();
        }
        let speed = wpm(&chars, now);
        if speed != shown {
            shown = speed;
            if writeln!(out, "w {speed}").and_then(|_| out.flush()).is_err() {
                return;
            }
        }

        if now.duration_since(last_scan) > RESCAN {
            last_scan = now;
            scan(&mut watched, &tx);
        }
    }
}
