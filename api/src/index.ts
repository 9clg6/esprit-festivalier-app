import { Hono } from "hono";
import { z } from "zod";
import { createApnsSender } from "./apns";

export type Env = {
  DB: D1Database;
  EVENTS: AnalyticsEngineDataset;
  ADMIN_TOKEN: string;
  APNS_TEAM_ID: string;
  APNS_KEY_ID: string;
  APNS_PRIVATE_KEY: string;
};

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

const device = z.strictObject({ token: z.string().regex(/^[0-9a-f]{64,200}$/), platform: z.literal("ios") });
const push = z.strictObject({ title: z.string(), body: z.string() });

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

// Push token only: headers (IP, UA) are never read.
app.post("/v1/devices", async (c) => {
  const parsed = device.safeParse(await c.req.json().catch(() => undefined));
  if (!parsed.success) return c.body(null, 400);
  await c.env.DB.prepare("INSERT OR IGNORE INTO devices (token, platform) VALUES (?, ?)")
    .bind(parsed.data.token, parsed.data.platform)
    .run();
  return c.body(null, 204);
});

// ponytail: sequential sends and plain token equality; fine for a test endpoint with few devices.
app.post("/v1/admin/test-push", async (c) => {
  if (c.req.header("authorization") !== `Bearer ${c.env.ADMIN_TOKEN}`) return c.body(null, 401);
  const parsed = push.safeParse(await c.req.json().catch(() => undefined));
  if (!parsed.success) return c.body(null, 400);
  const apns = createApnsSender({
    teamId: c.env.APNS_TEAM_ID,
    keyId: c.env.APNS_KEY_ID,
    privateKey: c.env.APNS_PRIVATE_KEY,
    production: true,
    fetch: (...a) => globalThis.fetch(...a),
  });
  const { results } = await c.env.DB.prepare("SELECT token FROM devices").all<{ token: string }>();
  let sent = 0;
  const gone: string[] = [];
  for (const { token } of results) {
    const r = await apns.send(token, parsed.data);
    if (r.status === "ok") sent++;
    else if (r.status === "invalid_token") gone.push(token);
  }
  if (gone.length) await c.env.DB.batch(gone.map((t) => c.env.DB.prepare("DELETE FROM devices WHERE token = ?").bind(t)));
  return c.json({ sent, invalid: gone.length });
});

export default app;
