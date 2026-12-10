import { SELF } from "cloudflare:test";
import { env } from "cloudflare:workers";
import { expect, it } from "vitest";

it("GET /v1/health answers ok, with the devices table migrated", async () => {
  const res = await SELF.fetch("https://example.com/v1/health");
  expect(await res.json()).toEqual({ ok: true });
  const row = await env.DB.prepare("SELECT name FROM sqlite_master WHERE name = 'devices'").first();
  expect(row).not.toBeNull();
});
