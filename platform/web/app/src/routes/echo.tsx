import { EchoPage } from "@jjforge/feature-echo";
import { createRoute } from "@tanstack/react-router";
import { rootRoute } from "./root";

export const echoRoute = createRoute({
  getParentRoute: () => rootRoute,
  path: "/",
  component: EchoPage,
});
