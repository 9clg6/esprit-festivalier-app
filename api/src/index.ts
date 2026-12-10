import { Hono } from "hono";

export type Env = { DB: D1Database; EVENTS: AnalyticsEngineDataset };

const app = new Hono<{ Bindings: Env }>();

app.get("/v1/health", (c) => c.json({ ok: true }));

export default app;
