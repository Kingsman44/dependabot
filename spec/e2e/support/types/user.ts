export interface User {
  name: string;
  password: string;
  role: "viewer" | "admin";
  authHeader: { Authorization: string };
}
