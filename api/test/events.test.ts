// STORY-030 server side: POST /v1/events takes the app's anonymous batch
// ({"events":[{type, festivalId|articleId, day}]}, see AudienceEvent.swift) and writes to Analytics Engine.
// Assumed API: src/index.ts default export is the Hono app; `app.fetch(req, env)` with env.EVENTS.writeDataPoint
// called once per event with exactly { blobs: [type, festivalId|articleId, day] }.
import { describe, expect, it, vi } from "vitest";
import app from "../src/index";

const MAX_BATCH = 500; // same cap as the app

function setup() {
  const writeDataPoint = vi.fn();
  const env = { EVENTS: { writeDataPoint }, DB: {} } as never;
  const post = (body: unknown, headers: Record<string, string> = {}) =>
    app.fetch(
      new Request("https://example.com/v1/events", {
        method: "POST",
        headers: { "content-type": "application/json", ...headers },
        body: typeof body === "string" ? body : JSON.stringify(body),
      }),
      env,
    );
  return { writeDataPoint, post };
}

const festival = { type: "festival_view", festivalId: "hellfest", day: "2027-06-19" };
const article = { type: "article_view", articleId: "10675", day: "2027-06-19" };

describe("POST /v1/events", () => {
  it("accepts a valid batch with 204 and writes one data point per event", async () => {
    const { post, writeDataPoint } = setup();
    const res = await post({ events: [festival, article] });
    expect(res.status).toBe(204);
    expect(writeDataPoint).toHaveBeenCalledTimes(2);
    expect(writeDataPoint).toHaveBeenNthCalledWith(1, { blobs: ["festival_view", "hellfest", "2027-06-19"] });
    expect(writeDataPoint).toHaveBeenNthCalledWith(2, { blobs: ["article_view", "10675", "2027-06-19"] });
  });

  it.each(["festival_view", "favorite_add", "ticket_click", "discount_use"])("accepts %s with a festivalId", async (type) => {
    const { post, writeDataPoint } = setup();
    expect((await post({ events: [{ type, festivalId: "f", day: "2027-06-19" }] })).status).toBe(204);
    expect(writeDataPoint).toHaveBeenCalledWith({ blobs: [type, "f", "2027-06-19"] });
  });

  it("stores nothing about the sender: no IP, no user agent, no header", async () => {
    const { post, writeDataPoint } = setup();
    await post({ events: [festival] }, {
      "user-agent": "SecretAgent/9.9",
      "cf-connecting-ip": "203.0.113.7",
      "x-forwarded-for": "203.0.113.8",
      authorization: "Bearer abc",
    });
    const point = writeDataPoint.mock.calls[0][0];
    expect(Object.keys(point)).toEqual(["blobs"]);
    expect(point.blobs).toHaveLength(3);
    const dump = JSON.stringify(writeDataPoint.mock.calls);
    for (const leak of ["SecretAgent", "203.0.113", "abc"]) expect(dump).not.toContain(leak);
  });

  it("accepts a batch of exactly the maximum size", async () => {
    const { post, writeDataPoint } = setup();
    const res = await post({ events: Array.from({ length: MAX_BATCH }, () => festival) });
    expect(res.status).toBe(204);
    expect(writeDataPoint).toHaveBeenCalledTimes(MAX_BATCH);
  });

  it("refuses a batch above the maximum size and writes nothing", async () => {
    const { post, writeDataPoint } = setup();
    const res = await post({ events: Array.from({ length: MAX_BATCH + 1 }, () => festival) });
    expect([400, 413]).toContain(res.status);
    expect(writeDataPoint).not.toHaveBeenCalled();
  });

  const bad: [string, unknown][] = [
    ["an empty batch", { events: [] }],
    ["a missing events list", {}],
    ["an unknown type", { events: [{ ...festival, type: "page_scroll" }] }],
    ["a festival event without festivalId", { events: [{ type: "festival_view", day: "2027-06-19" }] }],
    ["an article event without articleId", { events: [{ type: "article_view", day: "2027-06-19" }] }],
    ["an article event carrying a festivalId instead", { events: [{ type: "article_view", festivalId: "f", day: "2027-06-19" }] }],
    ["a festival event carrying an articleId", { events: [{ ...festival, articleId: "1" }] }],
    ["an empty festivalId", { events: [{ ...festival, festivalId: "" }] }],
    ["a missing day", { events: [{ type: "festival_view", festivalId: "f" }] }],
    ["a day with a time", { events: [{ ...festival, day: "2027-06-19T10:00:00Z" }] }],
    ["a day in the wrong format", { events: [{ ...festival, day: "19/06/2027" }] }],
    ["a day that does not exist", { events: [{ ...festival, day: "2027-13-45" }] }],
    ["an extra key on an event", { events: [{ ...festival, userId: "u1" }] }],
    ["a device id", { events: [{ ...festival, deviceId: "d1" }] }],
    ["an extra key on the batch", { events: [festival], userId: "u1" }],
    ["a body that is not JSON", "not json"],
    ["events that are not an array", { events: festival }],
  ];
  it.each(bad)("answers 400 and writes nothing for %s", async (_name, body) => {
    const { post, writeDataPoint } = setup();
    const res = await post(body);
    expect(res.status).toBe(400);
    expect(writeDataPoint).not.toHaveBeenCalled();
  });

  it("writes nothing when one event of the batch is invalid", async () => {
    const { post, writeDataPoint } = setup();
    const res = await post({ events: [festival, { ...festival, type: "nope" }] });
    expect(res.status).toBe(400);
    expect(writeDataPoint).not.toHaveBeenCalled();
  });
});
