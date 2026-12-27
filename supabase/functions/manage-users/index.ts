import { createClient } from "npm:@supabase/supabase-js@2";

const ROLES = ["admin", "sponsor", "pr", "member", "marathon_admin", "marathon"];
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
};
const reply = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

  const token = (req.headers.get("Authorization") ?? "").replace("Bearer ", "");
  const { data: { user } } = await admin.auth.getUser(token);
  if (!user) return reply(401, { error: "Please log in again" });
  const { data: me } = await admin.from("profiles").select("role, active").eq("id", user.id).single();
  if (me?.role !== "super" || !me.active) return reply(403, { error: "Only the super admin can do this" });

  const { action, id, name, username, password, role } = await req.json();
  if (role !== undefined && !ROLES.includes(role)) return reply(400, { error: "Choose a role" });
  if (password !== undefined && String(password).length < 8) return reply(400, { error: "Use at least 8 characters" });

  if (action === "create") {
    if (typeof username !== "string" || !/^[a-z0-9][a-z0-9._-]{2,29}$/.test(username)) return reply(400, { error: "Choose a username of 3 or more letters or numbers" });
    const email = `${username}@warroom.invalid`; // Stands in for an address. Never shown, never receives mail.
    if (!name || !password || !role) return reply(400, { error: "Fill in every field" });
    const { data, error } = await admin.auth.admin.createUser({
      email, password, email_confirm: true, user_metadata: { choose_password: true },
    });
    if (error) return reply(400, { error: error.code === "email_exists" ? "Someone already uses this username" : error.message });
    const { error: e2 } = await admin.from("profiles").insert({ id: data.user.id, name, username, role });
    if (e2) {
      await admin.auth.admin.deleteUser(data.user.id);
      return reply(400, { error: e2.message });
    }
    return reply(200, { id: data.user.id });
  }

  // Every other action needs an existing person who is not the super admin
  const { data: target } = await admin.from("profiles").select("role").eq("id", id).single();
  if (!target) return reply(404, { error: "Person not found" });
  if (target.role === "super") return reply(403, { error: "The super admin cannot be changed here" });

  if (action === "update") {
    const change: Record<string, unknown> = {};
    if (name) change.name = name;
    if (role) change.role = role;
    if (Object.keys(change).length) {
      const { error } = await admin.from("profiles").update(change).eq("id", id);
      if (error) return reply(400, { error: error.message });
    }
    if (password) {
      const { error } = await admin.auth.admin.updateUserById(id, {
        password, user_metadata: { choose_password: true },
      });
      if (error) return reply(400, { error: error.message });
    }
    return reply(200, { ok: true });
  }

  if (action === "remove" || action === "restore") {
    const off = action === "remove";
    const { error } = await admin.from("profiles").update({ active: !off }).eq("id", id);
    if (error) return reply(400, { error: error.message });
    const { error: e2 } = await admin.auth.admin.updateUserById(id, { ban_duration: off ? "876000h" : "none" });
    if (e2) return reply(400, { error: e2.message });
    return reply(200, { ok: true });
  }
  // The login goes, and the person with it. What they added stays, without their name.
  if (action === "delete") {
    const { error } = await admin.auth.admin.deleteUser(id);
    return error ? reply(400, { error: "This user could not be deleted. Try again" }) : reply(200, { ok: true });
  }
  return reply(400, { error: "Unknown action" });
});
