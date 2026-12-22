import { afterEach, describe, expect, it, vi } from "vitest";
import { customFetch, traceOf } from "./custom-fetch";

const trace = "4bf92f3577b34da6a3ce929d0e0e4736";
const traceresponse = `00-${trace}-00f067aa0ba902b7-01`;

describe("customFetch", () => {
  afterEach(() => {
    vi.unstubAllGlobals();
  });

  it("returns the body, the status, and the headers", async () => {
    const fetch = vi
      .fn()
      .mockResolvedValue(
        Response.json({ message: "hi" }, { headers: { traceresponse } }),
      );
    vi.stubGlobal("fetch", fetch);
    const init = { method: "POST", body: JSON.stringify({ message: "hi" }) };

    const result = await customFetch<{ data: unknown; headers: Headers }>(
      "/api/v1/echo",
      init,
    );

    expect(result.data).toEqual({ message: "hi" });
    expect(traceOf(result.headers)).toBe(trace);
    expect(fetch).toHaveBeenCalledWith("/api/v1/echo", init);
  });

  it("throws on an error status, naming the trace", async () => {
    vi.stubGlobal(
      "fetch",
      vi
        .fn()
        .mockResolvedValue(
          new Response("nope", { status: 502, headers: { traceresponse } }),
        ),
    );

    await expect(customFetch("/api/v1/echo", {})).rejects.toThrow(
      `trace ${trace}`,
    );
  });
});
