import type { D1Migration } from "@cloudflare/vitest-plugin";

declare global {
  namespace Cloudflare {
    interface Env {
      DB: D1Database;
      EVENTS: AnalyticsEngineDataset;
      ADMIN_TOKEN: string;
      APNS_TEAM_ID: string;
      APNS_KEY_ID: string;
      APNS_PRIVATE_KEY: string;
      TEST_MIGRATIONS: D1Migration[];
    }
  }
}
