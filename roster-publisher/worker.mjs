import { Buffer } from "node:buffer";

const origin = "https://302stang86.github.io";
const allowedEmail = "mp1@firedefense.com";
const repo = "https://api.github.com/repos/302stang86/fdfd";
const limit = 12 * 1024 * 1024;

export default {
  async fetch(request, env) {
    const headers = {
      "Access-Control-Allow-Origin": origin,
      "Access-Control-Allow-Headers": "Authorization, Content-Type",
      "Access-Control-Allow-Methods": "POST, OPTIONS",
      "Cache-Control": "no-store",
      Vary: "Origin",
    };
    const reply = (message, status) => Response.json({ message }, { status, headers });
    if (request.method === "GET" && new URL(request.url).pathname === "/health") {
      return Response.json({ message: "Field Day roster publisher is running.", revision: "github-diagnostics-v4" }, { headers });
    }
    if (request.headers.get("Origin") !== origin) return reply("Origin denied.", 403);
    const route = /^\/roster\/(0|[1-9]|1[0-2])$/.exec(new URL(request.url).pathname);
    if (!route) return reply("Select a valid roster slot.", 404);
    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers });
    if (request.method !== "POST") return reply("Method unavailable.", 405);
    if (!env.GITHUB_TOKEN || !env.FIREBASE_API_KEY || !env.FIREBASE_PUBLISHER_UID) {
      return reply("Roster publishing is awaiting setup.", 503);
    }
    const token = request.headers.get("Authorization")?.match(/^Bearer (\S{1,8192})$/)?.[1];
    if (!token) return reply("Sign in with the roster publisher account.", 401);
    const length = Number(request.headers.get("Content-Length"));
    if (!Number.isInteger(length) || length < 20 || length > limit) {
      return reply("The compressed model must be under 12 MiB.", 413);
    }
    try {
      const identity = await fetch(
        "https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=" + encodeURIComponent(env.FIREBASE_API_KEY),
        { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ idToken: token }) },
      );
      if (!identity.ok) return reply("Sign in again before publishing.", 401);
      const user = (await identity.json()).users?.[0];
      if (!user || user.email?.toLowerCase() !== allowedEmail || user.disabled) {
        return reply("Sign in with the roster publisher's Firebase account.", 403);
      }
      if (user.localId !== env.FIREBASE_PUBLISHER_UID.trim()) {
        return reply("The publisher UID in Cloudflare does not match this Firebase account.", 403);
      }
      if (!user.emailVerified) {
        return reply("Verify your Firebase account email before publishing.", 403);
      }
      const model = new Uint8Array(await request.arrayBuffer());
      if (model.length !== length || model[0] !== 31 || model[1] !== 139 || model[2] !== 8) {
        return reply("The compressed model is invalid.", 400);
      }
      const slot = Number(route[1]);
      const path = slot === 5 ? "assets/models/characters/bunny_cosplay.glb.gz" : `assets/models/roster/${slot}.glb.gz`;
      const githubHeaders = {
        Accept: "application/vnd.github+json",
        Authorization: "Bearer " + env.GITHUB_TOKEN.trim(),
        "User-Agent": "Field-Day-Roster-Publisher",
      };
      const url = `${repo}/contents/${path}`;
      const current = await fetch(url + "?ref=main", {
        headers: { Accept: "application/vnd.github.object+json", "User-Agent": githubHeaders["User-Agent"] },
      });
      if (!current.ok && current.status !== 404) return reply(`GitHub could not read the public roster slot (HTTP ${current.status}).`, 502);
      const sha = current.ok ? (await current.json()).sha : undefined;
      const result = await fetch(url, {
        method: "PUT",
        headers: { ...githubHeaders, "Content-Type": "application/json" },
        body: JSON.stringify({ branch: "main", message: `Update Field Day roster slot ${slot}`, content: Buffer.from(model.buffer, model.byteOffset, model.byteLength).toString("base64"), sha }),
      });
      if (result.status === 409) return reply("The slot changed while you were publishing. Retry when ready.", 409);
      if (!result.ok) {
        const error = await result.json().catch(() => ({}));
        const detail = typeof error.message === "string" ? error.message : "";
        if (/protected branch|repository rule|GH013/i.test(detail)) {
          return reply("GitHub repository rules blocked the roster update to main.", 502);
        }
        if (result.status === 401) return reply("GitHub rejected the Worker token. Check whether it expired or was revoked.", 502);
        if (result.status === 403 || result.status === 404) {
          return reply("GitHub denied the roster write. Check that GITHUB_TOKEN has Contents: Read and write for 302stang86/fdfd.", 502);
        }
        return reply(`GitHub rejected the roster write (HTTP ${result.status}).`, 502);
      }
      const { commit } = await result.json();
      return Response.json({ message: "Submitted to GitHub. The new build will appear after validation and deployment.", commit: commit.sha }, { status: 202, headers });
    } catch {
      return reply("Could not publish the character. Check the deployment before retrying.", 502);
    }
  },
};
