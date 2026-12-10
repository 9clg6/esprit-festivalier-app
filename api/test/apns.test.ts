// APNs sender (pure, no network). Assumed API in src/apns.ts:
//   export type ApnsResult =
//     | { status: "ok" }
//     | { status: "invalid_token"; reason: string }            // 410 Unregistered, 400 BadDeviceToken: drop the token
//     | { status: "retry"; reason: string }                     // 429, 5xx: try again later
//     | { status: "error"; reason: string }                     // any other 4xx: not the token's fault, not retryable
//   export function createApnsSender(opts: {
//     teamId: string; keyId: string; privateKey: string /* PEM PKCS#8 .p8 */;
//     production?: boolean /* default false = sandbox */; bundleId?: string /* default fr.espritfestivalier.app */;
//     fetch: typeof fetch; now?: () => number /* ms, default Date.now */;
//   }): { send(deviceToken: string, alert: { title: string; body: string }): Promise<ApnsResult> };
import { beforeAll, describe, expect, it, vi } from "vitest";
import { createApnsSender } from "../src/apns";

const b64urlToBytes = (s: string) => Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/")), (c) => c.charCodeAt(0));
const b64urlToJson = (s: string) => JSON.parse(new TextDecoder().decode(b64urlToBytes(s)));

let pem: string;
let publicKey: CryptoKey;
beforeAll(async () => {
  const pair = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
  const pkcs8 = new Uint8Array(await crypto.subtle.exportKey("pkcs8", pair.privateKey));
  pem = ["-----BEGIN " + "PRIVATE KEY-----", ...btoa(String.fromCharCode(...pkcs8)).match(/.{1,64}/g)!, "-----END " + "PRIVATE KEY-----"].join("\n");
  publicKey = pair.publicKey;
});

const TOKEN = "0".repeat(64);
const ALERT = { title: "Hellfest", body: "Nouvel article" };

function setup(response: () => Response = () => new Response(null, { status: 200 })) {
  let clock = 1_800_000_000_000;
  const fetchMock = vi.fn(async (_url: string | URL | Request, _init?: RequestInit) => response());
  const make = (extra: object = {}) =>
    createApnsSender({ teamId: "TEAM123456", keyId: "KEY1234567", privateKey: pem, fetch: fetchMock as never, now: () => clock, ...extra });
  return { fetchMock, make, advance: (ms: number) => (clock += ms), clock: () => clock };
}
const call = (m: ReturnType<typeof setup>["fetchMock"], i = 0) => ({ url: String(m.mock.calls[i][0]), init: m.mock.calls[i][1] as RequestInit });
const jwtOf = (init: RequestInit) => (init.headers as Record<string, string>)["authorization"].replace(/^bearer /, "");

describe("APNs request", () => {
  it("POSTs to the sandbox host by default, with topic, push type and the alert payload", async () => {
    const s = setup();
    await s.make().send(TOKEN, ALERT);
    const { url, init } = call(s.fetchMock);
    expect(url).toBe(`https://api.sandbox.push.apple.com/3/device/${TOKEN}`);
    expect(init.method).toBe("POST");
    const h = init.headers as Record<string, string>;
    expect(h["apns-topic"]).toBe("fr.espritfestivalier.app");
    expect(h["apns-push-type"]).toBe("alert");
    expect(h["authorization"]).toMatch(/^bearer [\w-]+\.[\w-]+\.[\w-]+$/);
    expect(JSON.parse(init.body as string)).toEqual({ aps: { alert: ALERT } });
  });

  it("uses the production host when asked", async () => {
    const s = setup();
    await s.make({ production: true }).send(TOKEN, ALERT);
    expect(call(s.fetchMock).url).toBe(`https://api.push.apple.com/3/device/${TOKEN}`);
  });

  it("uses a custom bundle id as topic", async () => {
    const s = setup();
    await s.make({ bundleId: "fr.example.other" }).send(TOKEN, ALERT);
    expect((call(s.fetchMock).init.headers as Record<string, string>)["apns-topic"]).toBe("fr.example.other");
  });
});

describe("APNs provider token (JWT)", () => {
  it("has an ES256 header with the kid, claims iss=teamId and iat=now (seconds)", async () => {
    const s = setup();
    await s.make().send(TOKEN, ALERT);
    const [h, c] = jwtOf(call(s.fetchMock).init).split(".");
    expect(b64urlToJson(h)).toEqual({ alg: "ES256", kid: "KEY1234567" });
    expect(b64urlToJson(c)).toEqual({ iss: "TEAM123456", iat: Math.floor(s.clock() / 1000) });
  });

  it("carries a raw 64-byte ES256 signature that the public key verifies", async () => {
    const s = setup();
    await s.make().send(TOKEN, ALERT);
    const [h, c, sig] = jwtOf(call(s.fetchMock).init).split(".");
    const raw = b64urlToBytes(sig);
    expect(raw.length).toBe(64);
    const ok = await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, publicKey, raw, new TextEncoder().encode(`${h}.${c}`));
    expect(ok).toBe(true);
  });

  it("is reused for less than 60 minutes", async () => {
    const s = setup();
    const sender = s.make();
    await sender.send(TOKEN, ALERT);
    s.advance(59 * 60_000);
    await sender.send(TOKEN, ALERT);
    expect(jwtOf(call(s.fetchMock, 1).init)).toBe(jwtOf(call(s.fetchMock, 0).init));
  });

  it("is refreshed once 60 minutes have passed", async () => {
    const s = setup();
    const sender = s.make();
    await sender.send(TOKEN, ALERT);
    s.advance(60 * 60_000);
    await sender.send(TOKEN, ALERT);
    const second = jwtOf(call(s.fetchMock, 1).init);
    expect(second).not.toBe(jwtOf(call(s.fetchMock, 0).init));
    expect(b64urlToJson(second.split(".")[1]).iat).toBe(Math.floor(s.clock() / 1000));
  });
});

describe("APNs responses", () => {
  const json = (status: number, reason: string) => () => new Response(JSON.stringify({ reason }), { status });

  it("200 is ok", async () => {
    expect(await setup().make().send(TOKEN, ALERT)).toEqual({ status: "ok" });
  });
  it("410 Unregistered makes the token invalid", async () => {
    expect(await setup(json(410, "Unregistered")).make().send(TOKEN, ALERT)).toEqual({ status: "invalid_token", reason: "Unregistered" });
  });
  it("400 BadDeviceToken makes the token invalid", async () => {
    expect(await setup(json(400, "BadDeviceToken")).make().send(TOKEN, ALERT)).toEqual({ status: "invalid_token", reason: "BadDeviceToken" });
  });
  it.each([[429, "TooManyRequests"], [500, "InternalServerError"], [503, "ServiceUnavailable"]])("%i is retryable", async (code, reason) => {
    expect(await setup(json(code, reason)).make().send(TOKEN, ALERT)).toEqual({ status: "retry", reason });
  });
  it("another 4xx (403 InvalidProviderToken) is an error, neither invalid token nor retry", async () => {
    expect(await setup(json(403, "InvalidProviderToken")).make().send(TOKEN, ALERT)).toEqual({ status: "error", reason: "InvalidProviderToken" });
  });
  it("a 5xx without a JSON body is still retryable", async () => {
    expect((await setup(() => new Response("oops", { status: 502 })).make().send(TOKEN, ALERT)).status).toBe("retry");
  });
  it("a network failure is retryable, not thrown", async () => {
    const s = setup();
    s.fetchMock.mockRejectedValueOnce(new Error("network down"));
    expect((await s.make().send(TOKEN, ALERT)).status).toBe("retry");
  });
});
