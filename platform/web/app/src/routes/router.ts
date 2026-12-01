import { createRouter } from "@tanstack/react-router";
import { echoRoute } from "./echo";
import { rootRoute } from "./root";

// Each route lives in its own file in this folder, as ADR 0008 decides, and
// this tree is the only place that knows how they nest.
/** @public */
export const router = createRouter({
  routeTree: rootRoute.addChildren([echoRoute]),
});

declare module "@tanstack/react-router" {
  interface Register {
    router: typeof router;
  }
}
