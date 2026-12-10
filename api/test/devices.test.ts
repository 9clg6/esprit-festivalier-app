// STORY-009: POST /v1/devices registers an iPhone push token (body {"token": 64..200 lowercase hex, "platform": "ios"}).
// Assumed API: default export of src/index.ts; 204 + one row in D1 `devices`; idempotent; strict body; headers never stored.
import { env } from "cloudflare:workers";
import { beforeEach, describe, expect, it } from "vitest";
import app from "../src/index";

const TOKEN = "ab12".repeat(16); // 64 hex

const post = (body: unknown, headers: Record<string, string> = {}) =>
  app.fetch(
    new Request("https://example.com/v1/devices", {
      method: "POST",
      headers: { "content-type": "application/json", ...headers },
      body: typeof body === "string" ? body : JSON.stringify(body),
    }),
    { DB: env.DB, EVENTS: { writeDataPoint() {} } } as never,
  );
const rows = async () => (await env.DB.prepare("SELECT token, platform, created_at FROM devices").all()).results;

beforeEach(async () => {
  await env.DB.exec("DELETE FROM devices");
});

describe("POST /v1/devices", () => {
  it("registers a token: 204 and one row", async () => {
    const res = await post({ token: TOKEN, platform: "ios" });
    expect(res.status).toBe(204);
    expect(await rows()).toMatchObject([{ token: TOKEN, platform: "ios" }]);
  });

  it("posting the same token twice stays 204 with a single row", async () => {
    expect((await post({ token: TOKEN, platform: "ios" })).status).toBe(204);
    expect((await post({ token: TOKEN, platform: "ios" })).status).toBe(204);
    expect(await rows()).toHaveLength(1);
  });

  it("accepts the maximum token length (200 hex)", async () => {
    expect((await post({ token: "f".repeat(200), platform: "ios" })).status).toBe(204);
  });

  it.each([
    ["too short (63)", { token: "a".repeat(63), platform: "ios" }],
    ["too long (201)", { token: "a".repeat(201), platform: "ios" }],
    ["uppercase hex", { token: "A".repeat(64), platform: "ios" }],
    ["not hex", { token: "z".repeat(64), platform: "ios" }],
    ["unknown platform", { token: TOKEN, platform: "android" }],
    ["missing platform", { token: TOKEN }],
    ["missing token", { platform: "ios" }],
    ["extra field (strict)", { token: TOKEN, platform: "ios", userId: "x" }],
    ["not an object", [TOKEN]],
    ["not JSON", "nope{"],
  ])("rejects an invalid body with 400 and stores nothing: %s", async (_name, body) => {
    expect((await post(body as never)).status).toBe(400);
    expect(await rows()).toHaveLength(0);
  });

  it("stores nothing about the sender: no IP, no user agent", async () => {
    await post({ token: TOKEN, platform: "ios" }, { "user-agent": "SecretAgent/9.9", "cf-connecting-ip": "203.0.113.7" });
    const dump = JSON.stringify(await rows());
    for (const leak of ["SecretAgent", "203.0.113"]) expect(dump).not.toContain(leak);
  });
});
