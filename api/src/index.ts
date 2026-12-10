import { Hono } from "hono";
import { z } from "zod";

export type Env = { DB: D1Database; EVENTS: AnalyticsEngineDataset };

const day = z
  .string()
  .regex(/^\d{4}-\d{2}-\d{2}$/)
  .refine((s) => {
    const d = new Date(`${s}T00:00:00Z`);
    return !Number.isNaN(d.getTime()) && d.toISOString().startsWith(s);
  });
const id = z.string().min(1);
const event = z.union([
  z.strictObject({ type: z.enum(["festival_view", "favorite_add", "ticket_click", "discount_use"]), festivalId: id, day }),
  z.strictObject({ type: z.literal("article_view"), articleId: id, day }),
]);
const batch = z.strictObject({ events: z.array(event).min(1).max(500) });

const app = new Hono<{ Bindings: Env }>();

app.get("/v1/health", (c) => c.json({ ok: true }));

// Anonymous audience events: only type, id and day are stored; headers (IP, UA) are never read.
app.post("/v1/events", async (c) => {
  const body = await c.req.json().catch(() => undefined);
  const parsed = batch.safeParse(body);
  if (!parsed.success) return c.body(null, 400);
  for (const e of parsed.data.events) {
    c.env.EVENTS.writeDataPoint({ blobs: [e.type, "festivalId" in e ? e.festivalId : e.articleId, e.day] });
  }
  return c.body(null, 204);
});

export default app;
