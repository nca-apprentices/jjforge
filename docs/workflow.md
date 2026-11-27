# Workflow

Work is planned in GitHub issues and the
[jjforge Project](https://github.com/orgs/nca-apprentices/projects/1). Status
lives in issues, and the design lives in the repository. A requirement issue
holds its statement and its functional requirements. The spec page of its
epic, in [specs/](specs/README.md), holds the design.

## Issues

| Type        | Answers                                    | Done when                                                                       |
| ----------- | ------------------------------------------ | ------------------------------------------------------------------------------- |
| Epic        | What can be demonstrated when it is done   | Demo shown and exit criteria hold                                               |
| Requirement | What must be true, tested from the outside | Its build PR merged with `Closes #n`, so its scenarios pass and none is pending |

The other types are Task and Bug. A task is engineering work that no
requirement states, such as moving the web app into its own image. A
requirement or a task is a sub-issue of its epic. The issue forms set the
type.

A [milestone](https://github.com/nca-apprentices/jjforge/milestones) is a
state of the forge, defined in its description. An epic or a task carries one
once it is planned. A requirement carries none, because its epic's covers it.

## Rules

1. **A requirement's statement names no interface.** It says what a person
   can do and how that is tested. It never names an endpoint, a command, or
   a technology. Limits such as latency or size are allowed. Its functional
   requirements, which the spec PR adds below the statement, name the
   routes and commands.
2. **An epic is specified before its requirements are built**, as
   [ADR 0004](adr/0004-specified-tested-built.md) decides. One spec PR writes
   the epic's page in [specs/](specs/README.md), which lists every
   requirement, and the functional requirements in each requirement issue.
   [Specifying and building](#specifying-and-building) lists the steps.
3. **The issue number is the reference.** A spec section, a build PR, and a
   commit cite `#35`. A title holds no ID, because the number and the type
   already identify the issue.

## Specifying and building

One spec PR specifies a whole epic in its page under
[specs/](specs/README.md). Then one build PR per requirement builds it, as
[ADR 0004](adr/0004-specified-tested-built.md) decides:

```mermaid
flowchart LR
    epic(["Epic"])
    spec["Spec PR, by anyone<br/>the epic's page, pending scenarios, contract"]
    specified(["Epic specified"])
    build["Build PR per requirement, not by the spec's author<br/>scenarios no longer pending, code"]
    built(["Requirement built"])
    epic --> spec --> specified --> build --> built
    build -. "a scenario or a flow that can't be built as written" .-> spec
```

| PR    | Covers                              | Title                                    | Body                                     |
| ----- | ----------------------------------- | ---------------------------------------- | ---------------------------------------- |
| Spec  | an epic, with every requirement     | `spec: <what people can do>`             | `Part of #<epic>`                        |
| Build | one requirement                     | `feat(<module>): <what a person can do>` | `Closes #<n>` and what the checks showed |

In a spec PR:

1. Write the epic's page with its design and a line for every requirement
   under `## Requirements`, in the format the specs README gives, and add
   its row there. Write each requirement's functional requirements into its
   issue.
2. Write each requirement's scenarios as `<issue number>-<slug>.hurl` in
   `e2e/http/` or `<issue number>-<slug>.bats` in `e2e/cli/`,
   with `# pending` as the first line. A scenario uses concrete values and
   checks the problem code of every refusal. Link it from the page's
   requirement line and from the issue.
3. Change `contracts/openapi/` and `contracts/proto/` until every assert is
   expressible.
4. Run `mise run lint` and `mise run api:breaking`.

In a build PR:

1. Remove the `# pending` line from the requirement's scenarios. Start
   `mise run up`, and watch `mise run e2e` fail.
2. Build along the Flow section. A controller overrides the generated method,
   as [ADR 0003](adr/0003-checked-code-rules.md) decides. Nothing else in the
   spec changes.
3. Run `mise run test`, `mise run lint`, and `mise run e2e`. Check that
   `mise run compose logs` shows no error and that the state the Persistence
   section names exists.

`mise run prose` fails a requirement that a page lists without a scenario,
and a scenario that no page lists. `mise run e2e` fails a pending scenario that
passes. CI adds three checks:

- The Spec workflow fails a build PR whose `Closes #<n>` names a requirement
  that no spec page on the base branch lists, whose page still has open
  questions, or that still has a pending scenario.
- It fails a breaking REST change, because a version changes only by
  addition, as [ADR 0001](adr/0001-native-jj-without-git.md) decides.
- `buf breaking` guards every proto against `main`, because the server, vcs,
  and `jf` run different versions during a rolling deploy and long after it.

## Tracking

The only label is `good first issue`, which GitHub lists on the repository's
contribute page. It marks a task or a requirement with clear steps and a
small scope.

The Project tracks each issue's status. An epic's start and target dates
place it on the Project's roadmap, and its milestone's due date bounds them.
