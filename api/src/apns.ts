// APNs sender: ES256 provider token via WebCrypto, one HTTP/2 POST per device.
export type ApnsResult =
  | { status: "ok" }
  | { status: "invalid_token"; reason: string }
  | { status: "retry"; reason: string }
  | { status: "error"; reason: string };

type Opts = {
  teamId: string;
  keyId: string;
  privateKey: string;
  production?: boolean;
  bundleId?: string;
  fetch: typeof fetch;
  now?: () => number;
};

const b64url = (bytes: Uint8Array) =>
  btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const b64urlJson = (v: object) => b64url(new TextEncoder().encode(JSON.stringify(v)));

export function createApnsSender(opts: Opts) {
  const now = opts.now ?? Date.now;
  const host = opts.production ? "https://api.push.apple.com" : "https://api.sandbox.push.apple.com";
  const topic = opts.bundleId ?? "fr.espritfestivalier.app";
  let key: Promise<CryptoKey> | undefined;
  let jwt: { value: string; at: number } | undefined;

  async function token(): Promise<string> {
    const t = now();
    if (jwt && t - jwt.at < 60 * 60_000) return jwt.value;
    key ??= crypto.subtle.importKey(
      "pkcs8",
      Uint8Array.from(atob(opts.privateKey.replace(/-----[A-Z ]+-----|\s/g, "")), (c) => c.charCodeAt(0)),
      { name: "ECDSA", namedCurve: "P-256" },
      false,
      ["sign"],
    );
    const unsigned = `${b64urlJson({ alg: "ES256", kid: opts.keyId })}.${b64urlJson({ iss: opts.teamId, iat: Math.floor(t / 1000) })}`;
    const sig = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, await key, new TextEncoder().encode(unsigned));
    jwt = { value: `${unsigned}.${b64url(new Uint8Array(sig))}`, at: t };
    return jwt.value;
  }

  return {
    async send(deviceToken: string, alert: { title: string; body: string }): Promise<ApnsResult> {
      let res: Response;
      try {
        res = await opts.fetch(`${host}/3/device/${deviceToken}`, {
          method: "POST",
          headers: {
            authorization: `bearer ${await token()}`,
            "apns-topic": topic,
            "apns-push-type": "alert",
          },
          body: JSON.stringify({ aps: { alert } }),
        });
      } catch {
        return { status: "retry", reason: "network" };
      }
      if (res.ok) return { status: "ok" };
      const reason = await res.json().then((j) => (j as { reason?: string }).reason ?? "", () => "") || `HTTP ${res.status}`;
      if (res.status === 410 || (res.status === 400 && reason === "BadDeviceToken")) return { status: "invalid_token", reason };
      if (res.status === 429 || res.status >= 500) return { status: "retry", reason };
      return { status: "error", reason };
    },
  };
}
