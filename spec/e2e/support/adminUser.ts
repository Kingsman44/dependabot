import type { User } from "./types/user";

export const adminUser: User = {
  authHeader: { Authorization: `Basic ${btoa("admin:test")}` },
  name: "admin",
  password: "test",
  role: "admin"
};
