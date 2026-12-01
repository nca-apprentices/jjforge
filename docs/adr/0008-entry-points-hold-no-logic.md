# 0008. Entry points hold no logic

Status: proposed, 2026-12-01. Deciders: jjforge maintainers.

## Context

The first module with real operations, `identity` in #6, put OAuth rules
into its controller: the controller chose the grant, checked which fields
each grant needs, and refused unknown grants. Its exception handler ran a
sign-in a second time from the raw parameters. Each controller called
services, properties, and key stores of the `application` layer directly,
so a change behind the layer reached the web. The web app had the same
problem at its other end: one `main.tsx` held every route, parsed every
address, and decided where a sign-in leads, and no route checked that a
person is signed in.

ADR 0003 said that a module's top-level package is its API and that
`application` implements it. It didn't say what the API looks like, and it
let `web` use `application`.

Where a module's expected outcomes go:

```yaml table
- Option: Exceptions from the services, mapped by an exception handler
  Cost: No signature names an outcome, so a new refusal compiles without a mapping and answers 500.
- Option: Sealed results in the module's API
  Cost: Each outcome is a type. Chosen.
```

How the web app declares its routes:

```yaml table
- Option: Every route in main.tsx
  Cost: The file grows with each page, and nothing separates a route from the app's start.
- Option: File-based routes of the TanStack Router plugin
  Cost: It generates the route tree, which tsc needs before the plugin runs, so the tree is committed or a second generator runs first.
- Option: Code-based routes, one file per route
  Cost: Each route names its parent by hand. Chosen.
```

## Decision

### A server module

- A module's API, its top-level package, holds interfaces of what it
  offers, named by what they do, such as `Sessions` or `RepoCommands`, and
  the values and results they take and answer. `application` implements
  them.
- An outcome that a caller handles is a case of a sealed result in the
  API. A refused grant is one, and so is a taken name. An exception is a
  fault: a bug, or a dependency that fails.
- The API names only API types, Kotlin and Java types, and the APIs of the
  modules that `allowedDependencies` names. It names no Spring, Jakarta,
  layer, or generated type. `ArchitectureTest` checks it.
- An ID that another module may store, such as `PrincipalId`, is a value
  class in the API, so a UUID of one kind never reaches a parameter of
  another.
- An event in the API only gains fields, each with a default. A field that
  changes its meaning or its type makes a new event, because the publication
  registry holds events across a deploy.
- Every public type and function of the API carries KDoc that states what
  null means, when a side effect happens, and which requirement decides it.
  detekt's `UndocumentedPublicClass` and `UndocumentedPublicFunction` check
  the API packages.
- A module's tests call its API and check its results and events, so they
  hold while the code behind the API changes.
- `web` uses its module's API and `domain`, never `application`,
  `persistence`, or `client`. `ArchitectureTest` checks it, and ADR 0003
  draws the layers without an arrow from `web` to `application`.
- An implementation of an API declares nothing beside it. Every method of a
  controller overrides its generated interface, and every public method of
  a service in `application` overrides its module's API. A helper is a
  top-level function, or a class of its own. `ArchitectureTest` checks it.
- A controller operation maps the request to API values, calls one method of
  its module's API, and maps the result to the answer with a `when` that has
  no `else`. Reading a header, a cookie, or the caller is mapping.
  `ArchitectureTest` fails a controller method that calls more than one API
  method. The contract fixes an operation's parameters, so detekt's
  `LongParameterList` skips controllers.

### The web app

- `app/src/routes/` holds one file per route, which exports the route. A
  route validates its own search parameters, and mounts a feature's page.
  `app/src/routes/router.ts` assembles the tree, and `main.tsx` only
  renders it.
- A pathless layout route, `signed-in`, checks in `beforeLoad` that a
  person is signed in, and otherwise redirects to `/sign-in` with the
  address to return to. Every page that needs a person sits below it.
- Only a route file imports a feature. The Biome rule `noRestrictedImports`
  fails the build on an import of `@jjforge/feature-*` elsewhere in `app/`.

## Consequences

- An exception handler of a module maps faults only, so a refusal never
  depends on which handler a request reaches.
- A test of a module calls its API and checks the result, so it survives
  any change behind the API.
