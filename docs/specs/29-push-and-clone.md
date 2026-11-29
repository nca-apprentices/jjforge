# Push and clone

The native sync of [#29](https://github.com/nca-apprentices/jjforge/issues/29).
vcs owns it, and `jf` speaks it over `sync/v1`, as
[ADR 0001](../adr/0001-native-jj-without-git.md) decides. The repository
lives in the object store, as
[ADR 0002](../adr/0002-state-boundaries-and-tokens.md) decides.

The spike [#62](https://github.com/nca-apprentices/jjforge/issues/62)
answered how `jf` and vcs build operations and how the store packs objects.
Each open question at the end of this page names the issue of the spike
that answers it. No requirement on this page is built until that section is
gone.

The scenarios create their repositories through the REST API of
[#23](https://github.com/nca-apprentices/jjforge/issues/23), and act as the
people of its seed.

## Requirements

Each issue states its requirement and lists its functional requirements,
each with an ID such as 30.1, which its scenario names.

- [#30](https://github.com/nca-apprentices/jjforge/issues/30) Clone a repository. Flow: [clone and fetch](#clone-and-fetch). Scenario: [30-repo-clone.bats](../../e2e/cli/30-repo-clone.bats).
- [#31](https://github.com/nca-apprentices/jjforge/issues/31) Push a jj repository. Flow: [push](#push). Scenario: [31-repo-push.bats](../../e2e/cli/31-repo-push.bats).
- [#32](https://github.com/nca-apprentices/jjforge/issues/32) A pushed bookmark is visible at once. Flow: [push](#push). Scenario: [32-push-visible.bats](../../e2e/cli/32-push-visible.bats).
- [#33](https://github.com/nca-apprentices/jjforge/issues/33) A rejected push changes nothing. Flow: [push](#push). Scenario: [33-push-atomic.bats](../../e2e/cli/33-push-atomic.bats).
- [#88](https://github.com/nca-apprentices/jjforge/issues/88) Import an existing jj repository. Flow: [import](#import). Scenario: [88-repo-import.bats](../../e2e/cli/88-repo-import.bats).
- [#89](https://github.com/nca-apprentices/jjforge/issues/89) Two pushes at once lose nothing. Flow: [push](#push). Scenario: [89-concurrent-push.bats](../../e2e/cli/89-concurrent-push.bats).
- [#90](https://github.com/nca-apprentices/jjforge/issues/90) A large clone is usable at once. Flow: [clone and fetch](#clone-and-fetch). Scenario: [90-lazy-clone.bats](../../e2e/cli/90-lazy-clone.bats).
- [#97](https://github.com/nca-apprentices/jjforge/issues/97) A pushed repository survives a restart. Flow: [push](#push). Scenario: [97-survives-restart.bats](../../e2e/cli/97-survives-restart.bats).
- [#101](https://github.com/nca-apprentices/jjforge/issues/101) Fetch into an existing clone. Flow: [clone and fetch](#clone-and-fetch). Scenario: [101-repo-fetch.bats](../../e2e/cli/101-repo-fetch.bats).
- [#102](https://github.com/nca-apprentices/jjforge/issues/102) Each operation names who made it. Flow: [push](#push). Scenario: [102-operation-author.bats](../../e2e/cli/102-operation-author.bats).
- [#103](https://github.com/nca-apprentices/jjforge/issues/103) A clone shows how each change evolved. Flow: [push](#push). Scenario: [103-change-history.bats](../../e2e/cli/103-change-history.bats).

## Out of scope

- Reading a repository that git backs. `jf` has no git in it, as
  [ADR 0001](../adr/0001-native-jj-without-git.md) decides, so an import
  reads only a repository on jj's own backend until
  [#120](https://github.com/nca-apprentices/jjforge/issues/120) answers how
  to import one that git backs.
- Protected bookmarks and the landing queue, which the
  [review model](143-review-model.md) specifies.
- Collecting unreachable objects. Nothing is collected, as
  [ADR 0002](../adr/0002-state-boundaries-and-tokens.md) decides.
- Checking the committer and the signature of each pushed commit, which
  [ADR 0007](../adr/0007-one-identity-for-access-and-signatures.md)
  decides. Its requirements aren't filed.

## Flow

### Push

Operation `publish` by principal P, from `jf push`.

```mermaid
sequenceDiagram
    participant jf
    participant vcs
    participant store as object store

    jf->>vcs: GET head
    jf->>vcs: POST objects/missing
    jf->>vcs: POST objects, the missing ones
    vcs->>store: PUT pool/seg/{segment}, then pool/idx/{segment}
    vcs-->>jf: Uploaded with the segment
    jf->>vcs: POST publish, If-Match: head, with the segments
    vcs->>store: PUT op/{view}, op/{operation}, then HEAD with If-Match
    vcs-->>jf: 200 with the new operation, or 412 with the current head
```

1. Principal: `jf` names the principal of `JJFORGE_TOKEN` as
   `Authorization: Bearer {name}`, and vcs looks the name up in
   `VCS_PRINCIPALS` on every route. A missing or unknown name is refused: 401
   `unauthenticated`. A principal without a scope for the
   organization gets 404 `not_found`, and one with read scope only 403
   `forbidden`.
2. Objects: `jf` walks the commits that the pushed bookmarks reach and the
   forge's heads don't, and asks which objects vcs lacks, one generation of
   the tree at a time. An object vcs holds reaches only objects it holds,
   so the walk stops there. vcs decodes every uploaded object and refuses a
   malformed one, an operation, or a view: 400 `invalid`. It names each
   object by the BLAKE3 hash of its bytes and writes the upload as one
   segment with its index. `jf` bundles objects up to 16 MiB per upload and
   refuses an object of more than 63 MiB before it uploads anything. The earlier
   versions of a pushed change that the forge holds become its
   predecessors. A version between them that never left the clone stays
   private, so a push publishes only what the pushed commits reach.
3. Publish: vcs refuses a stale head, named in the body and in `If-Match`,
   or a bookmark whose `old_target` differs from the view at `HEAD`: 412
   `precondition_failed` with the current head in `ETag`. It refuses a
   segment the repository lacks, and a new visible commit that reaches an
   object that neither the log nor the segments of the publish hold: 400 `invalid`.
4. Operation: vcs loads the repository at `HEAD` with jj-lib, over its own
   index. A `MutableRepo` adds each new bookmark target and each of
   `head_ids` as a head, sets the bookmarks, and removes each commit that
   `commit_predecessors` names as replaced and each of `hidden_ids` from the
   heads. jj-lib keeps the heads consistent. vcs writes the view, then the
   operation with P, the delegation chain, its own time, the predecessors,
   and the segments, then moves `HEAD` with `If-Match`.
5. Race: on 412 `jf` fetches, merges, and publishes again after a random
   wait that doubles each time, at most ten times until
   [#110](https://github.com/nca-apprentices/jjforge/issues/110) measures
   the limit. A pushed bookmark that ends up conflicted stops the push.
6. Local view: `jf` fetches the new operation, so `<name>@forge` shows what
   the forge holds.

### Clone and fetch

1. `jf clone` creates the workspace with the store type `jjforge` and
   records the clone address in `.jj/repo/forge/url`.
2. `jf` reads `head`, then `operations?since=` the forge operation it
   fetched last, from `.jj/repo/forge/head`. It writes the operations and
   views to its op store as the same bytes, so each keeps its ID.
3. `jf` fetches the commits that the new views' heads reach, and the
   earlier versions that the new operations name, one generation per
   request, and no tree or file. The forge holds everything these reach,
   as step 3 of the push decides.
4. One transaction merges the forge's operation into the local head with
   `Transaction::merge_operation`, and rebases local descendants of
   rewritten commits. The merge starts from the forge operation that the
   view's `<name>@forge` bookmarks reflect, which is the one fetched last
   unless `jj op restore` or `jj undo` took the view back. It sets each
   `<name>@forge` to the forge's target, and its operation has both heads as
   parents. `jf` records the forge's head as fetched. A push whose view
   lags the last fetch fetches first, so it moves no bookmark back. jj
   undoes no merge, so `jf undo` of a fetch restores its first parent, and
   the next fetch brings the forge's operations back.
5. A clone then starts a new change on `main@forge`, or on the root commit,
   and checks it out.
6. The working copy reads trees and files through the backend. A read that
   misses the local store fetches the object from vcs, and a tree brings the
   entries it names in one more request. Each fetched object stays in
   `.jj/repo/store`, as
   [ADR 0001](../adr/0001-native-jj-without-git.md) decides.

### Import

`jf import` opens the local repository through jj-lib's factories, reads
each commit with `Backend::read_commit`, writes it in the store format with
the same change ID, and pushes the result as one operation.

## Persistence

The object store holds each repository at `t/{org}/r/{repo}/`, as
[ADR 0002](../adr/0002-state-boundaries-and-tokens.md) decides:

```text
pool/seg/{segment}   the encoded objects of one upload, one after another
pool/idx/{segment}   where each object of the segment starts and ends
op/{hash}            operations and views
HEAD                 the current operation and review operation, as an
                     encoded store.v1.Head
SERVED               written once, when vcs creates the repository
```

- A segment's ID is the hash of its bytes. Its index is `JJFIDX01`
  followed by one entry per object, sorted by hash, with no hash twice: the
  32-byte hash, the offset as 8 bytes, and the length as 4 bytes, both
  big-endian, and a byte that is 1 for a commit or a tree. A reader finds an
  object with one range read, and the check of a publish reads only the
  commits and trees, at most 16 MiB at once.
- An operation's `segment_ids` name the segments of the objects it made
  visible, so the log alone finds every object. vcs keeps a catalog per
  repository in memory, built from the log, and adds the operations that
  `HEAD` reaches since it last looked.
- vcs keeps jj's index of each repository under its cache directory, and
  rebuilds it from the log when the directory is gone.
- A clone keeps one file per object under `.jj/repo/store/` and
  `.jj/repo/op_store/`, named by its ID in hexadecimal. `.jj/repo/forge/`
  holds the clone address and the last fetched head.

A push touches no Postgres table.

## Architecture

The paths cross three crates. Each crate exposes only the items below, and
keeps the rest in private modules, as
[ADR 0003](../adr/0003-checked-code-rules.md) decides. Only the store crate
depends on jj-lib and on `object_store`, which cargo-deny checks.

| Crate | Item                                   | Kind        | Role                                                                                                                                                                                       |
| ----- | -------------------------------------- | ----------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| store | `OperationId`, `ObjectId`, `SegmentId` | struct      | The 32-byte BLAKE3 IDs that both sides name operations, objects, and segments by, with their hexadecimal form.                                                                             |
| store | `Published`                            | enumeration | `Moved` with the new operation, or `Stale` with the current head.                                                                                                                          |
| store | `client`                               | module      | `jf`'s side. jj-cli loads the store type through it, and a clone syncs with its forge through it.                                                                                          |
| store | `client::factories`, `init`, `config`  | function    | Register the store type `jjforge` with a backend that fetches from the clone's forge, create a workspace on it, and turn off predecessors in commits.                                      |
| store | `client::Fetch`, `Transport`           | trait       | The `sync/v1` calls the backend and the client make. `jf` implements both.                                                                                                                 |
| store | `client::Forge`                        | struct      | `fetch` and `push`, `jf`'s side of the Flow section, each answering `Synced`.                                                                                                              |
| store | `client::forge_url`, `set_forge_url`   | function    | Read and record the clone address under `.jj/repo/forge/`, next to the last fetched head.                                                                                                  |
| store | `client::start_on_main`                | function    | Starts the working copy of a clone on `main@forge`.                                                                                                                                        |
| store | `client::follow_working_copy`          | function    | Checks out the working-copy commit when a fetch rebased it.                                                                                                                                |
| store | `client::undo_fetch`                   | function    | Restores the clone from before a fetch, which `jf undo` calls, because jj undoes no merge operation.                                                                                       |
| store | `server`                               | module      | vcs's side: the repositories in the object store.                                                                                                                                          |
| store | `server::Repos`, `Repo`                | struct      | The repositories under one object store URL, and one repository, which vcs opens by its two IDs for every route.                                                                           |
| store | `Repo::create`, `delete`               | method      | Write `HEAD` at the root operation, or remove the prefix, for [#25](https://github.com/nca-apprentices/jjforge/issues/25) and [#28](https://github.com/nca-apprentices/jjforge/issues/28). |
| store | `Repo::head`                           | method      | Reads `HEAD`. A repository without one doesn't exist.                                                                                                                                      |
| store | `Repo::missing`                        | method      | Answers which of a list of IDs the log doesn't reach.                                                                                                                                      |
| store | `Repo::upload`                         | method      | Verifies and writes objects as one segment with its index.                                                                                                                                 |
| store | `Repo::fetch`                          | method      | Reads objects by ID, one range read per segment.                                                                                                                                           |
| store | `Repo::operations_since`               | method      | Reads the operations and views after an operation.                                                                                                                                         |
| store | `Repo::publish`                        | method      | Builds the view with jj-lib, writes it and the operation, and moves `HEAD` by compare-and-swap.                                                                                            |
| store | `server::Author`                       | struct      | The subject and the delegation chain that go into the operation's metadata.                                                                                                                |
| vcs   | `gate`                                 | module      | `Gate`, the one way a request reaches a `Repo`: it looks up the principal, checks the access, and records whom the span is for.                                                            |
| vcs   | `sync`                                 | module      | The `sync/v1` routes over HTTP, with a server span per request. Each handler takes a `Reader` or a `Writer` that the gate opened.                                                          |
| vcs   | `grpc`                                 | module      | `echo/v1`, and the `RepoService`, `HistoryService`, `FileService`, and `DiffService` of `source/v1` for the server, through the gate.                                                      |
| vcs   | `auth`                                 | module      | `Principals`, the names of the `VCS_PRINCIPALS` file and their scopes, which vcs trusts until the sign-in of #6.                                                                           |
| `jf`  | `commands`                             | module      | `clone`, `fetch`, `push`, and `import`, added to jj-cli, and a hook that lets `undo` undo a fetch.                                                                                         |
| `jf`  | `forge`                                | module      | `SyncClient`, the `sync/v1` client, which implements `Fetch` and `Transport` and names the principal of `JJFORGE_TOKEN`.                                                                   |

External systems and their twins in `deploy/compose.yaml`: the object
store as `seaweedfs`. vcs knows the principals of
`deploy/twins/principals`, one for each person of the seed and one
for the server, and the scenarios create repositories through `RepoService`
on vcs.

## Libraries

### jj-lib and jj-cli 0.47.1

Both are pinned to `=0.47.1` and built without git or watchman, as
[ADR 0001](../adr/0001-native-jj-without-git.md) decides. Only `jf` and the
store crate depend on them, as
[ADR 0003](../adr/0003-checked-code-rules.md) decides.

The store crate implements three traits and registers them under the store
type `jjforge` with `StoreFactories::add_backend`, `add_op_store`, and
`add_op_heads_store`. `jf` passes them to `CliRunner::add_store_factories`.

| Trait          | Methods jjforge implements                                                                                                                      | Over                                                                                                      |
| -------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------- |
| `Backend`      | `read_file`, `write_file`, `read_symlink`, `write_symlink`, `read_copy`, `write_copy`, `read_tree`, `write_tree`, `read_commit`, `write_commit` | `store.v1` objects named by BLAKE3                                                                        |
| `OpStore`      | `read_view`, `write_view`, `read_operation`, `write_operation`, `resolve_operation_id_prefix`                                                   | `op/{hash}`                                                                                               |
| `OpHeadsStore` | `get_op_heads`, `update_op_heads`, `lock`                                                                                                       | jj-lib's `SimpleOpHeadsStore` in `jf`. vcs reads and moves `HEAD` itself, so its store refuses both calls |

jjforge maps these jj-lib types onto `store.v1`:

| jj-lib type                   | Fields                                                                                                     | `store.v1`                     |
| ----------------------------- | ---------------------------------------------------------------------------------------------------------- | ------------------------------ |
| `backend::Commit`             | `parents`, `root_tree`, `conflict_labels`, `change_id`, `description`, `author`, `committer`, `secure_sig` | `Commit`                       |
| `backend::Tree`, `TreeValue`  | entries by name, each a file, a symbolic link, or a tree                                                   | `Tree`, `TreeEntry`, `FileRef` |
| `MergedTree`                  | a merge of tree IDs, which is how a commit holds a conflict                                                | `TreeMerge`                    |
| `backend::CopyHistory`        | `current_path`, `parents`, `salt`                                                                          | `CopyHistory`                  |
| `op_store::Operation`         | `view_id`, `parents`, `metadata`, `commit_predecessors`                                                    | `Operation`                    |
| `op_store::OperationMetadata` | `time`, `description`, `hostname`, `username`, `is_snapshot`, `workspace_name`, `attributes`               | `Operation`                    |
| `op_store::View`              | `head_ids`, `local_bookmarks`, `local_tags`, `remote_views`, `wc_commit_ids`                               | `View`                         |
| `op_store::RemoteView`        | `bookmarks` and `tags`, each a `RemoteRef` with its target and whether it is tracked                       | `RemoteView`, `RefTarget`      |

The calls jjforge makes beyond the traits:

- vcs: `RepoLoader::new` over its own stores, `load_at`, `MutableRepo::new`,
  `add_heads`, `set_local_bookmark_target`, `remove_head`, `consume`, and
  `IndexStore::write_index`. `Transaction` can't take predecessors from a
  request, so vcs writes the operation itself.
- `jf`: `OpStore::read_view`, `Transaction::merge_operation`,
  `MutableRepo::rebase_descendants`, `set_remote_bookmark`, and `set_view`,
  `CliRunner::add_dispatch_hook`,
  `ResolvedRevsetExpression` for the commits to push,
  `evolution::walk_predecessors`, and `Workspace::check_out`.

jjforge leaves these parts of jj-lib unused:

- `View::git_refs` and `View::git_heads`, the git backend, and the secret
  backend.
- `Commit::predecessors`, which jj deprecates. `jf` sets
  `experimental.record-predecessors-in-commit` to false, and
  `Operation.commit_predecessors` records the same.
- `Backend::get_related_copies`, which needs an index of copies the store
  doesn't keep, and copy records, which the store doesn't record yet.
- `OpStore::gc`, which does nothing, because nothing is collected.
- The index store and the working copy, which stay jj-lib's defaults:
  `DefaultIndexStore` builds its index locally from the commits, and
  `LocalWorkingCopy` checks out files on disk.

### `object_store` 0.14.2

The store crate reaches the object store through `object_store` with the
features `aws-base`, `fs`, `reqwest`, and `ring`, so its TLS runs on ring as
the rest of the stack does. It uses `get`, `get_ranges`, `put_opts` with
`PutMode::Create` for every immutable object and `PutMode::Update` with the
entity tag for `HEAD`, `list`, and `delete_stream`. A local disk has no
conditional replace, so vcs on `file://` moves `HEAD` under a lock of its
own process, and one process serves it.

## Security

- vcs authenticates no one until sign-in exists, as
  [#6](https://github.com/nca-apprentices/jjforge/issues/6) plans. It trusts
  the name in `Authorization: Bearer {name}` and grants that name the scopes
  of the `VCS_PRINCIPALS` file, so it serves only a network that its users
  share, such as compose. Without the file, vcs knows no principal and
  refuses every request with 401 `unauthenticated`, so a deployed vcs stays
  closed. A scope is `sync:read:{org}` or `sync:write:{org}`. Creating or
  deleting a repository through `RepoService` needs `sync:admin:{org}`,
  which a principal that pushes lacks. vcs ignores every name in the body of
  a publish, so an operation names the principal of the request.
- vcs doesn't check the committer of a pushed commit, which is text from
  the clone's configuration, until the requirements of
  [ADR 0007](../adr/0007-one-identity-for-access-and-signatures.md) are
  built.
- vcs verifies the hash of every object it reads back, decodes every
  uploaded object, and computes each object's name itself, so a client
  can't store bytes under another object's name.
- A publish makes visible only commits whose objects the repository holds,
  so a repository can't point at another repository's objects.
- A publish hides the commits it names as replaced. Until
  [#65](https://github.com/nca-apprentices/jjforge/issues/65) decides who
  may rewrite a change, any principal with write scope can hide a head, as
  it can move any bookmark.
- A request body has a limit of 64 MiB, answered with 413 before vcs reads
  it, and a request names at most 1,000 IDs, or 400 `invalid`. Every error,
  the ones the HTTP framework answers included, is
  `application/problem+json`. The limits per object and per bundle come
  from the measurement of [#110](https://github.com/nca-apprentices/jjforge/issues/110).

## Failures

A crash after a segment is written and before `HEAD` moves leaves a segment
that no operation names. Nobody reads it, and it costs storage only. A
publish that retries names it again, and the same objects write the same
segment.

A crash after the view or the operation is written and before `HEAD` moves
leaves objects that `HEAD` doesn't reach. The client gets no answer and
publishes again, which writes a new operation. The old one stays
unreachable.

A replica that loses its cache rebuilds jj's index from the log on the next
publish, and its catalog from the operations on the next read. A catalog
whose operations the log no longer reaches belongs to a repository created
again under the same IDs, so the replica builds it anew.

An attempt after a lost race names the segments that earlier attempts
uploaded, and uploads nothing again. A push that loses every retry reports
the race, and its segments stay in the store, which no operation names.

## Tests

- The store crate passes jj-lib's tests for a backend and an op store,
  ported to the `jjforge` store type, because jj-lib publishes no
  conformance tests, as
  [ADR 0001](../adr/0001-native-jj-without-git.md) decides.
- A round trip of each jj-lib type in the Libraries table through
  `store.v1` returns an equal value.
- An integration test of the store crate runs clones against one forge
  repository in process: a push that another clone fetches with the same
  IDs, lazy reads, two pushes at once, a conflict, and a rewritten change.
- `e2e/cli/sync.bats` runs two `jf` copies that push to one
  repository on SeaweedFS at once, as
  [#108](https://github.com/nca-apprentices/jjforge/issues/108) asks.

## Open questions

- The limits on push latency, retries, and upload size, from compare-and-swap
  on the cluster's SeaweedFS.
  [#110](https://github.com/nca-apprentices/jjforge/issues/110) answers it.
- The time until a clone of 100,000 files is usable with the lazy reads of
  the Flow section, for the limit of #90.
  [#109](https://github.com/nca-apprentices/jjforge/issues/109) answers it.
- How a person imports a repository that git backs, since `jf` has no git.
  [#120](https://github.com/nca-apprentices/jjforge/issues/120) answers it.
