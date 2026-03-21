import { User } from "./types/user";

export const adminUser: User = {
  name: "admin",
  password: "test",
  role: "admin",
  authHeader: { Authorization: `Basic ${btoa("admin:test")}` }
};
