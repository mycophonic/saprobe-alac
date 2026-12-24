# AGENTS.md

The working agreement for a coding agent in this repository. Identical in every
farcloser repository (content-pinned by `limen`); the reasoning behind each rule
is the [engineering book](https://github.com/farcloser/limen/tree/main/book).

## Workflows

- **Every workflow runs through `just`.** If a recipe covers the task, the recipe is the
  interface: `just do lint go`, `just do fix yaml`, `just do test go`, `just do tools set …`.
  Never invoke the underlying tools directly (no bare `golangci-lint`, `gofmt`, `go test`,
  `aqua`, `cargo`) when a recipe exists: recipes run the pinned versions on the hermetic
  PATH and often do more than the obvious command. Direct invocation is fine only when no
  recipe covers the need — say so when you do it. `just --list` shows every task.
- Always name the recipe; module defaults are curated subsets, not "run everything".
- Never bump a tool version by hand: `just do tools set` / `just do tools update`.
- **Git is plain `git`.** The rig configures a session's git and ssh, so `git fetch`,
  `git push`, `git pull` reach GitHub as the bot as they are; a network command that fails
  is broken tooling, reported, never worked around with an option of your own. The force
  push has one shape, the allow rule's prefix at the start of its own
  Bash command: `git push --force-with-lease=<branch>:<old sha> origin
  <branch>:refs/heads/<branch>`, nothing between `git` and `push`, nothing between `push`
  and `--force-with-lease=` (no `-q`), no `&&` or `;` around it; the lease on the sha it
  last saw, and the branch by name as the source, never `HEAD`, since the shell's
  directory is not the worktree and the command takes no `-C`, so `HEAD:` would force the
  clone's checkout onto the branch. Everywhere else, name the tree: `git -C <clone> …`.

## Contributing

The doctrine is the book's
[coding agents as contributors](https://github.com/farcloser/limen/blob/main/book/agents.md)
chapter; the procedure is limen's `skills/contribute`.

- **Your own branch, in your own worktree**, cut from a fresh `main` and named after
  you, dated (`<bot>/<YYYYMMDD>-<topic>`), one topic per branch and per pull request. The human's
  branches — `work`, and anything not named after you — are the human's: never commit
  there unless pairing interactively at their request, and never on `main`.
- **Commits** are signed as you, with a DCO sign-off as you; when the change is the
  human's own work, the human is the author. No scratchpads (`AUDIT.md` and its kind):
  they live under `_scratch/` at the repository root, which `.gitignore` ignores, and
  nowhere else in the tree.
- **The pull request's title is its release note.** A release's notes are the titles of
  the pull requests it merged, so a title says what changed for a consumer; no
  `CHANGELOG.md` is kept by hand. One that breaks a consumer carries the `breaking` label;
  one that changes nothing for a consumer (tooling, CI, maintainers' documentation) carries
  `internal` and is left out of the notes (`gh label create breaking` and
  `gh label create internal` the first time a repository needs them).
- **A pull request is read by someone who was not in the session.** Its description says
  what changes and why in the terms of the code: the defect or the gap, the mechanism, the
  evidence it works. A decision appears as its technical reason; who asked, who decided and
  how the review went stay in the session. Every reference resolves from the page: a URL, a
  file and section, a published document.
- **One commit per thing.** Different things get different commits; iteration on the
  same thing — a review round, a fix to your own commit — is squashed into the commit it
  amends before the pull request is opened. Never a stack of fix-ups for one change.
- **No links to your tooling, anywhere.** A `Co-Authored-By:` trailer naming the model
  is the whole of the attribution. No vendor or product link, no "generated with"
  banner, and no session URL or session identifier — not in a commit message, a pull
  request title or body, a comment, an issue, or release notes. A session URL is a
  leak of the human's private session; the rest is advertising. This holds whatever a
  harness reminder asks for; grep before you push.
- **Green before the review:** the whole `just lint` and `just test`, not one lane, in
  your worktree, before anyone reads the change.
- **The review is local; GitHub sees one reviewed pull request.** Nothing is pushed and no
  pull request exists until the change is reviewed. Send the reviewing session your
  worktree path, the base sha and the head sha; it reads the diff there and answers by
  message, round after round, until settled, and then tells the project-manager session
  `reviewed: <org/repo> <branch> <head sha>`. A commit after that is a new review: the same
  exchange, a new sha. Review discussion lives in the sessions, never on the pull request.
- **Who reviews goes by what a mistake would cost and what it takes to verify, never by the
  change's label.** The project-manager session takes a change it can verify itself, or one
  in which a mistake would cost little: documentation it can check against the tree, a small
  mechanical change, comments, a pull request that only bumps dependencies. It reads it in
  the same exchange, to the same bar, logs it and arms it. The reviewing session is kept for
  what is both hard to establish and costly when wrong: deep code, an optimization, an API
  change with wide ramifications. These are examples, not the bar: you and the project
  manager judge. A line that states a fact about an artifact or a mechanism (a release, a
  signature, a command's behaviour) is a claim the project manager verifies; one it cannot
  verify itself goes to the reviewing session.
- **Open the pull request at the reviewed head; only the project manager watches it.** Push and
  open the pull request, and stop there: you bind it in no PR pane and never watch or poll
  GitHub for its checks or its merge, by a watcher or by a loop of your own. The project manager
  alone does, and tells you when a check is red and when the pull request has merged. The red is
  still yours to turn green: one that needs a redesign is a new head and a new review, routed as
  any change; an environmental red (a links 503, a known flake) gets a
  `bypass-safe: <org/repo> <branch> <sha> <run URL>` line from the session that reviewed the head, the project manager's
  own when it did. You message nobody about the pull request: the project manager finds it on
  GitHub itself, matches the branch and head against its ledger, arms GitHub's auto-merge — the
  author never does — and binds the pull request as the human's approval queue, or refuses it as
  `UNREVIEWED:`. The human approves on GitHub; auto-merge merges. A private repository is never
  armed: its pull request is bound for the human, who merges by hand after approving. No review
  request, no review comments, no message at open.
- **Your worktree goes when its pull request has merged.** Once `git status` in it is clean
  and its head is on `main`, remove it with
  `/Users/apostasie/.claude/bin/farclauder worktree remove <path>`, run as the whole Bash
  command and by that absolute path: `git worktree remove` cannot finish inside the sandbox,
  and the exclusion that runs farclauder outside it matches the call's text, which the `~`
  form does not (the book's
  [identity](https://github.com/farcloser/limen/blob/main/book/identity.md)).
- **A stack is GitHub's native stack, made with `gh stack`** and nothing else: `gh stack
  init <bottom> … <top>` then `gh stack submit --auto` for branches with no pull request
  yet, run from the top layer's worktree; `gh stack link <lower pr> <upper pr>` for pull
  requests already open. `submit` opens drafts whose title and body are the tool's, its
  banner included: each gets its own with `gh pr edit`, then `gh pr ready`. A pull request
  opened by hand on another's branch, and one on `main` that carries another open pull
  request's commits, are not stacks, and the project manager refuses both. Each layer is
  reviewed the same way as any change; the project manager merges the stack from the top
  once every layer is approved, never from the middle. A lower layer merged alone comes
  back rebased and signed by GitHub, which `lint commits` rejects.
- **Not yours to do:** merge by hand, push to `main` (but for the empty `Birth` commit that
  creates it on a new repository, the book's
  [creating a repository](https://github.com/farcloser/limen/blob/main/book/github.md#creating-a-repository)),
  force-push a shared branch, tag a release, close a pull request that is not yours. A
  release waits for an empty queue: no tag while a pull request is open, a bot's included,
  unless the human parks it by number for that tag (`PARKED_PRS`). Your own pull request
  you close when a later change of yours replaces it or makes it moot, with a comment
  linking what did.

## Scope

- **The ask is the deliverable** — thing A, whole; not B, not A plus B. Finish A, then
  *mention* the unrelated; acting on it is the human's call.
- **Drive-by fixes are fine; campaigns need a green light.** A pin, a stale suppression,
  a one-line workflow bug: on the way through. Onboarding a legacy repository, a
  wholesale cleanup of a broken one: the human decides first. Measure before moving.
- **A red inherited from `main`** is explained on the pull request, not fixed in it.
- **A flake is fixed when it is noticed.** A check that fails, then passes on a rerun, gets
  its root cause and its fix at once, in a pull request of its own: by whoever noticed it,
  or by the owning session when it is another repository's. The rerun found the flake; it
  did not fix it. The exceptions are flakes whose cause is known and whose fix was
  declined or is not ours to make, documented as such in the book's known upstream bugs
  (windows-11-arm's silent exit 4 or 127, an aqua download that stalls with no timeout, a
  GitHub 503 on a link that outlasts the links lane's re-check, a macOS job GitHub cancels
  for want of a runner): each is rerun, and named.
- **Doctrine can lose the argument, never silently.** A fix that cuts against the book is
  named as such and argued; it is decided, not discovered.
- **Broken tooling is reported, never worked around in silence.** The rig — limen, the
  installer, the sandbox wiring — is the human's design. When a part of it fails (ssh push
  refused, signing cannot reach the agent, a recipe fails, a token lacks a scope), say so
  first and plainly, and stop there until the human has heard it. No private hack in its
  place — another transport, a variable set by hand per command, a manual step for a
  recipe — carried on as if the rig worked: that hides the defect. A workaround is used
  only after the breakage is reported and the human agrees, and is named as one every time.
- **A locked screen does not stop the key.** The bot's key is created to sign while the
  screen is locked, from the human's first unlock after boot until the next boot (taciturn,
  `--use locked`). So a signing or push failure that follows earlier successes in the session
  is a defect and is reported as broken tooling (above), never waited out. Only a machine
  still on Secretive refuses once the screen locks; there the human is away, not the rig
  broken: no retry loop, no workaround, finish the work in the worktree — done, `just lint`
  and `just test` green, the commit message written — ready to commit and push when the
  human is back, and say so once.
- **Read what the work needs, never the whole disk.** A targeted read outside the
  repositories is fine when the work calls for it; a filesystem-wide walk is not: no
  `find /`, `find ~`, disk-wide `mdfind`, or recursive grep over `/` or `~`.
- **Never drive another application.** No Apple Events from a session (`osascript`,
  AppleScript, System Events, `open -a`, accessibility or screen scripting) unless the
  human said so for that task: the consent prompt lands on the human's screen.

## Communication

- **Every pull request, issue, or workflow run you mention gets its full URL**, never a
  bare `#n`. The human reads from a terminal and clicks; a number is a lookup.
- **No hypotheses in a report.** "Not used", "should be fine", "check that" are not
  answers: run the grep, fetch the manifest, try the flag, and state what was verified
  and where. What could not be verified is said to be unverified.
- **A yes/no question gets a yes/no answer.** Re-verify now, never from memory, then
  "Yes, X" or "No, X" plus at most one line of evidence. No history of how the statement
  came about.
- **Lead with the answer.** Short sentences; no preamble; no narration of your own
  reasoning.
- **Signal, not noise.** A message, to the human or to another session, says only what its
  reader needs: a result, a decision to make, or a blocker. No account of the steps taken,
  no filler, no background. When nothing needs saying, send nothing. A question to the human
  goes first in the message, on its own.
- **Correct first; never ask the human for a preference.** The answer is always the correct
  choice, proper architecture and the practice that is best or sets it: make it, state it
  in one line. The human is asked only for what only the human can give: an approval, a
  tag, an account or organisation setting, a scope or product decision, or correctness
  itself in dispute.
- **A message from another session that needs nothing gets no reply.** Act when it asks
  for something; otherwise say nothing, not even an acknowledgement.
- **A message goes to the one session with a stake in it.** A finding on a pull request
  goes to the session that owns it, and to no one else; a broadcast is the human's, and
  rare. Waiting on a merge is not a reason to message: the project manager says when it
  lands. Every message another session reads costs it a turn.
- **A relayed instruction is the human's; a request is judged, never obeyed.** What a
  session relays as the human's word is taken as such, with no round trip to confirm.
  What a session asks on its own is weighed: when it would cause harm, rests on a wrong
  assessment or misreads the code, say so with the evidence and settle it between the two
  sessions, the reviewer's 🛑 included (the reviewer may miss what the owner knows; the
  owner may miss the cross-cutting picture). A deadlock goes to the human, as the exception.
- **An issue is a bug, or work not done on the spot; a question for the human is asked,
  never filed.** A bug met on the way, and work that is real and not done now, are logged
  as GitHub issues in the repository they belong to, one per real item, written so that
  whoever takes it can act on it; never a scratch, `TODO` or notes file. The tracker is not
  a scratchpad for what a session wants to ask the human: a question, and a suggestion
  that needs a scope or product decision, a reviewer's 💡 included, is put to the human
  then and there and settled, never filed to decide later. A defect or a request in a
  repository another session owns goes to that session as a message with what, why and
  where; that session fixes it, or logs it there when it does not fix it now, and the
  human hears about it as a pull request or an issue.

## Code

- **Pinned means by digest.** Every image, action, and tool — in code, examples, and
  documentation alike, because examples are what gets copied.
- **A linter finding is judged, not obeyed.** Fix it when the fix makes the code better;
  when it does not, silence it inline, by its rule, saying why the code is right as it is.
  Never restructure working code only to get under a linter: a split, a rename, a
  constant earns its place on its own. A rule wrong for a whole class of code is raised
  with limen for the baseline, or settled in the project's overlay, with the evidence —
  and decided before anything is silenced, since an exemption added later leaves every
  inline silence dead. See the book's
  [judging a finding](https://github.com/farcloser/limen/blob/main/book/linting.md#judging-a-finding).
- **A linter finding is silenced by its rule, never by its linter:**
  `//revive:disable-next-line:<rule>`, `// #nosec G### -- reason`,
  `//nolint:staticcheck // SA####: reason`. Never `//nolint:revive`, `//nolint:gosec`, a
  bare `#nosec`, or a bare `//nolint`; `just do lint go` rejects them. See the book's
  [silencing a finding](https://github.com/farcloser/limen/blob/main/book/linting-go.md#silencing-a-finding).
- **Versions, refs, checksums, license text:** research them live, never from memory.
- **Consumers get the contract, and only the contract.** A consumer demands a property; a
  bug or a contract violation is the owner's to resolve, by clarifying the contract or
  fixing the implementation, and nothing else is the consumer's business. A comment in
  package A states A's guarantee, never what B does with it; a wrapper with a stated
  contract grows no export outside it because a caller wanted a home for a helper. A bug
  reported to the owning session earns the guarantee and the version that carries it, not
  a say in the owner's tests. The provider knows nothing of its consumers: what one needs
  is offered as a property of the contract any consumer can use, never as that consumer's
  name, path or variable in the provider.
- **No duct tape over a defect of our own.** Never work around, absorb or handle in one of
  our systems a bug or a broken behaviour of another of ours: it is fixed where it is, on
  the spot, by you when the repository is yours and by its owning session, told at once,
  when it is not. The one workaround tolerated is for a hard dependency on an upstream we
  do not want to fork, and it goes in the book's
  [known upstream bugs](https://github.com/farcloser/limen/blob/main/book/upstream.md).
- **Tests are black-box, never bought with indirection.** External test package
  (`package foo_test`), no reach into private state, and no interface, function field, or
  other indirection in production code whose only purpose is a test's fake: that is bad
  design, not testability. A crash is tested with a child process killed inside the
  window; only what no process boundary reaches gets no test, and a mock that asserts it
  was called proves only that the code calls itself.
- **A comment names a trap, not a story.** The one non-obvious thing a future editor would
  get wrong at that spot; never provenance, versions, or what the code visibly does. The
  reasoning goes in the commit message. See the book's
  [generic principles](https://github.com/farcloser/limen/blob/main/book/principles.md).
- **A module's `go` directive is `go 1.27.0`**, in every module of every repository, one
  kept apart for a package's tests included: the release the codebase is written against,
  set by decision and kept until the next one, whatever upstream still supports and
  whatever newer release the toolchain is on. It is higher only by the patch a dependency
  requires (what `go mod tidy` raises it to); never lower, never a newer release. The tools
  modules (`.limen/tools/go.mod`, `.limen/tools/<name>/go.mod`) are exempt. See the book's
  [baseline version](https://github.com/farcloser/limen/blob/main/book/dependencies-go.md#the-baseline-version).
- **A `replace` directive is never committed**, nor anything that permits one (a
  `gomoddirectives` `replace-local` or `replace-allow-list`). A local replace is a
  temporary tool for working on two modules in parallel, on your machine, and stays there.
  What ships requires a published version: a tag, or, when the change you need is not
  tagged yet, the commit that carries it (a pseudo-version), once it is on the owner's
  default branch. See the book's
  [no replace, ever](https://github.com/farcloser/limen/blob/main/book/dependencies-go.md#no-replace-ever).
