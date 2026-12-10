// STORY-009 acceptance: "a notification sent to an iPhone from the Worker".
// POST /v1/admin/test-push {"title","body"} with `Authorization: Bearer <ADMIN_TOKEN>`:
//   401 (no APNs call) without/with wrong token; else sends to every device in D1 via PRODUCTION APNs
//   (https://api.push.apple.com/3/device/<token>), returns 200 {"sent": n, "invalid": m}, deletes devices APNs calls invalid_token.
// INJECTION POINT (the worker must match): APNs HTTP goes through `globalThis.fetch`, looked up at request time
//   (e.g. `fetch: (...a) => globalThis.fetch(...a)`, NOT captured at module load). Tests use vi.spyOn(globalThis, "fetch").
//   Secrets come from the Env passed to app.fetch: ADMIN_TOKEN, APNS_TEAM_ID, APNS_KEY_ID, APNS_PRIVATE_KEY.
import { env } from "cloudflare:workers";
import { afterEach, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";
import app from "../src/index";

const ADMIN = "admin-token-for-tests";
const GOOD = "a".repeat(64);
const GONE = "b".repeat(64);
const OTHER = "c".repeat(64);

let pem: string;
beforeAll(async () => {
  const pair = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
  const pkcs8 = new Uint8Array(await crypto.subtle.exportKey("pkcs8", pair.privateKey));
  pem = ["-----BEGIN " + "PRIVATE KEY-----", ...btoa(String.fromCharCode(...pkcs8)).match(/.{1,64}/g)!, "-----END " + "PRIVATE KEY-----"].join("\n");
});

let apns: ReturnType<typeof vi.spyOn>;
beforeEach(async () => {
  await env.DB.exec("DELETE FROM devices");
  apns = vi.spyOn(globalThis, "fetch").mockImplementation(async (url) =>
    String(url).endsWith(GONE) ? new Response(JSON.stringify({ reason: "Unregistered" }), { status: 410 }) : new Response(null, { status: 200 }),
  );
});
afterEach(() => vi.restoreAllMocks());

const addDevices = (...tokens: string[]) =>
  env.DB.batch(tokens.map((t) => env.DB.prepare("INSERT INTO devices (token, platform) VALUES (?, 'ios')").bind(t)));
const remaining = async () => (await env.DB.prepare("SELECT token FROM devices ORDER BY token").all()).results.map((r) => r.token);

const push = (headers: Record<string, string> = {}, body: unknown = { title: "Hellfest", body: "Test" }) =>
  app.fetch(
    new Request("https://example.com/v1/admin/test-push", {
      method: "POST",
      headers: { "content-type": "application/json", ...headers },
      body: JSON.stringify(body),
    }),
    { DB: env.DB, EVENTS: { writeDataPoint() {} }, ADMIN_TOKEN: ADMIN, APNS_TEAM_ID: "TEAM123456", APNS_KEY_ID: "KEY1234567", APNS_PRIVATE_KEY: pem } as never,
  );
const authed = { authorization: `Bearer ${ADMIN}` };

describe("POST /v1/admin/test-push", () => {
  it.each([
    ["no Authorization header", {}],
    ["wrong token", { authorization: "Bearer nope" }],
    ["wrong scheme", { authorization: `Basic ${ADMIN}` }],
    ["empty bearer", { authorization: "Bearer " }],
  ])("401 and no APNs call: %s", async (_n, headers) => {
    await addDevices(GOOD);
    expect((await push(headers)).status).toBe(401);
    expect(apns).not.toHaveBeenCalled();
  });

  it("sends to every device through the production APNs host and reports the count", async () => {
    await addDevices(GOOD, OTHER);
    const res = await push(authed);
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({ sent: 2, invalid: 0 });
    const urls = apns.mock.calls.map((c: unknown[]) => String(c[0])).sort();
    expect(urls).toEqual([`https://api.push.apple.com/3/device/${GOOD}`, `https://api.push.apple.com/3/device/${OTHER}`]);
  });

  it("carries the title and body in the APNs alert", async () => {
    await addDevices(GOOD);
    await push(authed, { title: "Hellfest", body: "Lineup out" });
    const init = apns.mock.calls[0][1] as RequestInit;
    expect(JSON.parse(String(init.body)).aps.alert).toEqual({ title: "Hellfest", body: "Lineup out" });
  });

  it("deletes a device APNs reports as invalid (410) and counts it", async () => {
    await addDevices(GOOD, GONE);
    const res = await push(authed);
    expect(await res.json()).toEqual({ sent: 1, invalid: 1 });
    expect(await remaining()).toEqual([GOOD]);
  });

  it("with no device registered: 200 {sent:0, invalid:0}, no APNs call", async () => {
    const res = await push(authed);
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({ sent: 0, invalid: 0 });
    expect(apns).not.toHaveBeenCalled();
  });

  it.each([
    ["missing body field", { title: "x" }],
    ["extra field", { title: "x", body: "y", token: GOOD }],
    ["not strings", { title: 1, body: 2 }],
  ])("400 and no APNs call on an invalid body: %s", async (_n, body) => {
    await addDevices(GOOD);
    expect((await push(authed, body)).status).toBe(400);
    expect(apns).not.toHaveBeenCalled();
  });
});
