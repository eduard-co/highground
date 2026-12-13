# Tasks

Batchable requests are not done the moment they come in. Each one is written
down here as a task file, and later a **sweep** runs every task that is ready.

## File format

One Markdown file per task, named `NNN-short-slug.md` (three-digit id, then a
few lowercase words joined by hyphens), for example `001-show-all-files-in-xcode.md`.
Ids are never reused.

Each file starts with a header block, then fixed sections:

```markdown
# NNN: Title in plain words

- id: NNN
- title: Title in plain words
- status: todo            # todo | in-progress | done | blocked
- depends_on: []          # ids of tasks that must be done first, e.g. [001, 004]
- touches: [path/or/area] # files or areas this task changes
- created: YYYY-MM-DD

## Goal
What should be true when this is finished, in one or two sentences.

## Context
What is known so far: the request, what was found while writing the task,
relevant files and decisions.

## Steps (suggested)
1. A likely route. The person doing the task may change it if they find a better one.

## Done when
- Concrete, checkable conditions (a build passes, a file exists, something shows in Xcode).

## Notes
Open questions, risks, follow-ups. When the task finishes, add the commit
hash and anything the next person should know.
```

### Status values

- `todo`: written, not started.
- `in-progress`: a thread is working on it right now.
- `done`: finished and committed. Leave the file in place as a record.
- `blocked`: cannot go on without a decision or outside change. Say what it is
  waiting on in Notes.

### `touches`

List the files or folders the task will change (for example
`Highground.xcodeproj/project.xcproj`, `docs/`, `HighgroundCore/Sources/...`).
The sweep uses this to keep two tasks from editing the same files at the same
time.

## The sweep

1. Pick every task with `status: todo` whose `depends_on` tasks are all `done`.
2. Tasks whose `touches` overlap run one after another, in id order. Tasks that
   touch different files may run side by side.
3. Each task runs in its own thread. That thread sets `status: in-progress`,
   does the work, verifies it (a compile with `xcodebuild` and `swift test` for
   the core, no simulator runs), sets `status: done` with a short note, and makes
   **its own local commit** that stages only its own files, including the task file.
4. Nothing is pushed and no pull requests are opened unless Eduard asks.
5. Keep concurrency low (two at a time at most). The repo lives in
   iCloud-synced `~/Documents`, and many writers at once invite sync conflicts
   and `" 2"` duplicate files.
6. When a task cannot finish, set `status: blocked`, explain why in Notes, and
   leave the rest of the sweep running.

After the sweep, newly unblocked tasks (whose dependencies just finished) can
run in the next sweep.
