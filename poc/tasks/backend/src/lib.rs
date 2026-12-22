//! The backend of the module `tasks`: it runs inside the app's process, on threads of its own.
//!
//! Dart calls three functions and never waits in them. Every answer and every message of the backend's own goes to a Dart
//! port as one JSON text. A port that is gone just refuses the message, so nothing here can call into a closed module.

use std::ffi::{CString, c_char, c_void};
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::sync::mpsc::{Receiver, RecvTimeoutError, Sender, channel};
use std::thread::{self, JoinHandle};
use std::time::{Duration, Instant};

/// `Dart_CObject` of Flutter's `dart_native_api.h`, as far as a text needs it; the rest pads the C union to its size.
#[repr(C)]
pub struct DartObject {
    kind: i32,
    text: *const c_char,
    rest: [usize; 4],
}
const TEXT: i32 = 5;
type Post = unsafe extern "C" fn(port: i64, message: *mut DartObject) -> bool;

#[derive(Clone, Copy)]
struct Port {
    post: Post,
    number: i64,
}

impl Port {
    fn tell(self, json: String) {
        let Ok(text) = CString::new(json) else { return };
        let mut message = DartObject { kind: TEXT, text: text.as_ptr(), rest: [0; 4] };
        // Dart copies the text before it returns.
        unsafe { (self.post)(self.number, &mut message) };
    }
}

enum Command {
    Add,
    Work,
    Panic,
    Stop,
}

struct Task {
    id: usize,
    state: usize,
}
const STATES: [&str; 3] = ["waiting", "running", "finished"];

impl Task {
    fn json(&self) -> String {
        format!(r#"{{"id":{},"title":"Task {}","state":"{}"}}"#, self.id, self.id, STATES[self.state])
    }
}

fn add(tasks: &mut Vec<Task>, port: Port) {
    let task = Task { id: tasks.len() + 1, state: 0 };
    port.tell(format!(r#"{{"task":{}}}"#, task.json()));
    tasks.push(task);
}

/// Keeps one processor busy for three seconds, on a thread of its own.
fn work(port: Port) {
    thread::spawn(move || {
        let (began, mut found, mut n) = (Instant::now(), 0u32, 2u64);
        while began.elapsed() < Duration::from_secs(3) {
            found += u32::from((2..).take_while(|d| d * d <= n).all(|d| n % d != 0));
            n += 1;
        }
        port.tell(format!(r#"{{"note":"3 s of work: {found} primes below {n}"}}"#));
    });
}

fn run(commands: Receiver<Command>, port: Port) {
    let mut tasks = Vec::new();
    add(&mut tasks, port);
    let mut ticks = 0u32;
    let mut next = Instant::now() + Duration::from_secs(1);
    loop {
        match commands.recv_timeout(next.saturating_duration_since(Instant::now())) {
            Ok(Command::Stop) | Err(RecvTimeoutError::Disconnected) => return,
            Ok(Command::Add) => add(&mut tasks, port),
            Ok(Command::Work) => work(port),
            Ok(Command::Panic) => {
                if catch_unwind(AssertUnwindSafe(|| panic!("asked for"))).is_err() {
                    port.tell(r#"{"note":"A panic was caught, the backend goes on"}"#.into());
                }
            }
            Err(RecvTimeoutError::Timeout) => {
                next += Duration::from_secs(1);
                ticks += 1;
                if let Some(task) = tasks.iter_mut().find(|each| each.state + 1 < STATES.len()) {
                    task.state += 1;
                    port.tell(format!(r#"{{"task":{}}}"#, task.json()));
                }
                if ticks % 4 == 0 {
                    add(&mut tasks, port);
                }
            }
        }
    }
}

pub struct Backend {
    commands: Sender<Command>,
    thread: JoinHandle<()>,
}

/// Starts the backend. `post` is Dart's `NativeApi.postCObject`, `port` the port that hears the messages.
///
/// # Safety
/// `post` must be that function.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn backend_start(post: Post, port: i64) -> *mut Backend {
    let (commands, received) = channel();
    let port = Port { post, number: port };
    match thread::Builder::new().name("tasks-backend".into()).spawn(move || run(received, port)) {
        Ok(thread) => Box::into_raw(Box::new(Backend { commands, thread })),
        Err(_) => std::ptr::null_mut(),
    }
}

/// Hands over a command: 0 adds a task, 1 works for three seconds, 2 panics.
///
/// # Safety
/// `backend` must come from `backend_start` and not be stopped yet.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn backend_command(backend: *const Backend, command: i32) {
    let command = match command {
        0 => Command::Add,
        1 => Command::Work,
        2 => Command::Panic,
        _ => return,
    };
    let _ = unsafe { &*backend }.commands.send(command);
}

/// Stops the backend and waits for its thread. Dart calls it by a finalizer, also when the module is closed.
///
/// # Safety
/// `backend` must come from `backend_start` and not be used again.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn backend_stop(backend: *mut c_void) {
    let backend = unsafe { Box::from_raw(backend.cast::<Backend>()) };
    let _ = backend.commands.send(Command::Stop);
    let _ = backend.thread.join();
}
