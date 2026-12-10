import type { D1Migration } from "@cloudflare/vitest-plugin";

declare global {
  namespace Cloudflare {
    interface Env {
      DB: D1Database;
      EVENTS: AnalyticsEngineDataset;
      TEST_MIGRATIONS: D1Migration[];
    }
  }
}
