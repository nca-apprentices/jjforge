/**
 * The trace of a request, from the `traceresponse` header the server sets on
 * every response, so a person can quote it, as ADR 0005 decides.
 * @public
 */
export function traceOf(headers: Headers): string | undefined {
  return headers.get("traceresponse")?.split("-")[1];
}

/**
 * The fetch function every generated call uses.
 * Throws an error that names the trace when the server answers with an error.
 * @public
 */
export async function customFetch<T>(
  url: string,
  init: RequestInit,
): Promise<T> {
  const res = await fetch(url, init);
  const traceId = traceOf(res.headers);

  if (!res.ok) {
    throw new Error(
      `${res.status} ${res.statusText}, trace ${traceId ?? "unknown"}`,
    );
  }

  const body = [204, 205, 304].includes(res.status) ? null : await res.text();
  const data = body ? JSON.parse(body) : {};

  return { data, status: res.status, headers: res.headers } as T;
}
