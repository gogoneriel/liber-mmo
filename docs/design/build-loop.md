# Build loop — Pain, the nodes, and this repo

This is the contract for unattended building. The wallet-side Pain agent
and every Cursor session build against this file. The task queue is
[`backlog.md`](backlog.md); the vision is [`vision.md`](vision.md); the
live picture is `GET https://wallet.liberether.com/api/game-build/roadmap`
(same JSON as the operator card, no login).

Only roadmap items with `status: building` are worked. Node briefs
promise points only.

## Where state lives

- Git (`main`) holds the approved briefs and the finished code. A task is
  **done** when every file in its `target:` line exists on `main`.
- The wallet task feed (the `tasks` list in the roadmap endpoint) holds
  the live state: queued, claimed, submitted, merged, dropped, with the
  attempt number and the pull request link. No status flips in git are
  needed for work to flow.
- A task is **workable** only when all of these hold:
  `owner: node`, `status: ready`, none of its `target:` files exist on
  `main` yet, and every task in `depends:` already has its targets on
  `main`.

## Sizes and branches

- One node task is one script plus its unit test: pure static logic, no
  scene tree. The node provider caps a result at 20 files, 64 KB per file,
  200 KB total — briefs stay far under that.
- Node work lands on branches `node/<task-id>-a<attempt>` (for example
  `node/M2-01-a1`), one pull request per accepted result.
- Task refills land on branches `queue/<date>` and may only add lines to
  `backlog.md` and register the new test paths in
  `scripts/tests/run_tests.gd` (the runner skips files that are not
  merged yet, so registering early stays green).
- `tools/check-task-scope.sh` enforces both rules in CI, and Pain runs it
  again before merging. Any other branch is not this contract's business
  and waits for a human merge.

## Failure and rewards

- A rejected result goes back to the queue, at most **3 attempts** per
  task. After the third, the task is marked `dropped` in the feed and
  Cursor rewrites the brief before it returns to `ready`.
- Nodes earn points when the result is accepted. Points only — no money,
  tokens, or revenue share ever enters a brief.

## The Pain cycle

Every cycle, the Pain agent:

1. Reads `backlog.md` from `main` and computes the workable node tasks.
2. Enqueues one `game-code` job per workable task that has no open job
   and no open pull request. Payload: the task's `brief:` and
   `acceptance:` text verbatim, plus the full contents of every file in
   its `context:` line.
3. Turns an accepted result into a pull request on
   `node/<task-id>-a<attempt>` against `main`. The pull request body
   names the task id and its roadmap id.
4. Merges it only when ALL hold: CI green (check
   `gates + headless multiplayer test`), the scope check passes, Konan's
   review pass is on the pull request, and the branch is up to date with
   `main` (protection is strict). One merge at a time, oldest task id
   first.
5. Requeues a failure, at most three attempts, then marks it dropped.
6. Publishes every task in the roadmap `tasks` feed: task id, roadmap
   id, status, attempt, pull request link. That feed is what the operator
   card renders.

Pain merges only `node/*` results and `queue/*` refills. Everything else
in this repo waits for a human.

## Blockers only a human clears

- `main` branch protection must require the check name exactly as the
  workflow reports it: `gates + headless multiplayer test`.
- The pending non-node pull requests are merged by the owner, not by
  Pain.
