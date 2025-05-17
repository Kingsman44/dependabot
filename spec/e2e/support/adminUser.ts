import { User } from "./types/user";

export const adminUser: User = {
  name: "test",
  password: "test",
  role: "admin",
  authHeader: { Authorization: `Basic ${btoa("test:test")}` }
};
