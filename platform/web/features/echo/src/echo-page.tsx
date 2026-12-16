// biome-ignore lint/correctness/noPrivateImports: Orval generates useEcho without a @public tag.
import { traceOf, useEcho } from "@jjforge/api";
import { Button, Form, Output, Page, TextField } from "@jjforge/ui";
import { useForm } from "@tanstack/react-form";

/**
 * Sends a message through the server and vcs and shows what came back, with
 * the trace ID that finds the request in the trace store.
 * @public
 */
export function EchoPage() {
  const send = useEcho();
  const form = useForm({
    defaultValues: { message: "" },
    onSubmit: ({ value }) => send.mutate({ data: { message: value.message } }),
  });

  return (
    <Page title="jjforge">
      <Form onSubmit={() => void form.handleSubmit()}>
        <form.Field name="message">
          {(field) => (
            <TextField
              label="Message"
              value={field.state.value}
              onChange={field.handleChange}
            />
          )}
        </form.Field>
        <Button type="submit">Echo</Button>
      </Form>
      <Output>
        {send.isError ? String(send.error) : send.data?.data.message}
      </Output>
      {send.data && <Output>Trace {traceOf(send.data.headers)}</Output>}
    </Page>
  );
}
