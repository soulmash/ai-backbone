import assert from "node:assert/strict";
import http from "node:http";
import { promisify } from "node:util";
import { execFile, spawnSync } from "node:child_process";
import { existsSync } from "node:fs";
import { mkdtempSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from "node:fs";
import net from "node:net";
import { tmpdir } from "node:os";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..", "..");
const fixture = pathToFileURL(path.join(root, ".ai-backbone", "fixtures", "browser-page.html")).href;
const temporary = mkdtempSync(path.join(tmpdir(), "ai-backbone-browser-test-"));
const env = {
  ...process.env,
  AI_BACKBONE_BROWSER_DATA: path.join(temporary, "profiles"),
  AI_BACKBONE_BROWSER_TEST: "1",
};
let checks = 0;

const execute = promisify(execFile);

async function run(args, expected = 0) {
  const result = await execute("just", ["_browser", ...args], {
    cwd: root, env, timeout: 130000,
  }).catch(error => {
    if (error.killed || !Number.isInteger(error.code)) throw error;
    return error;
  });
  const output = result.stdout + result.stderr;
  assert.equal(result.code ?? 0, expected, `browser ${args[0]}: ${output.slice(-3000)}`);
  return output;
}

function portOpen(port) {
  return new Promise((resolve) => {
    const socket = net.createConnection({ host: "127.0.0.1", port });
    const timer = setTimeout(() => {
      socket.destroy();
      resolve(false);
    }, 1500);
    socket.once("connect", () => {
      clearTimeout(timer);
      socket.destroy();
      resolve(true);
    });
    socket.once("error", () => {
      clearTimeout(timer);
      resolve(false);
    });
  });
}

function state() {
  const profiles = readdirSync(env.AI_BACKBONE_BROWSER_DATA);
  assert.equal(profiles.length, 1);
  const profile = path.join(env.AI_BACKBONE_BROWSER_DATA, profiles[0]);
  const statePath = path.join(profile, "state.json");
  return { profile, statePath, value: JSON.parse(readFileSync(statePath, "utf8")) };
}

async function main() {
  const probe = spawnSync("just", ["_browser", "executable"], { cwd: root, env, encoding: "utf8", timeout: 130000 });
  if (probe.status !== 0) {
    console.log("SKIP console window: Playwright Chromium is not installed or its pinned package is unavailable offline.");
    console.log("Install with: npx --yes playwright-core@1.66.1 install chromium");
    return;
  }

  const server = http.createServer((request, response) => {
    response.setHeader("Content-Type", "text/html");
    if (request.url === "/denied") response.setHeader("X-Frame-Options", "DENY");
    response.end(`
      <main>
        <button onclick="this.textContent='Child clicked'">Shared action</button>
        <button>Prefer text</button>
        <button onclick="this.textContent='Applied'">Apply in frame</button>
        <button onclick="this.textContent='Wrong click'">Duplicate</button>
        <label>Child note<input oninput="echo.textContent=this.value"></label><output id="echo"></output>
        <label>Child password<input type="password" value="hidden-value"
          oninput="statusText.textContent='Changed'"></label><span id="statusText">Unchanged</span>
        <label for="editor">Child editor</label><textarea id="editor">replace me</textarea>
        <label>Child terminal<input onkeydown="if(event.key==='Enter') log.textContent='ran '+this.value"></label>
        <pre id="log" data-terminal-output></pre>
        <div id="host"></div>
        <iframe title="Nested pane" srcdoc="<button onclick='this.textContent=123'>Nested action</button>
          <p>${"x".repeat(20000)}cut here</p>"></iframe>
      </main>
      <script>
        host.attachShadow({mode:'open'}).innerHTML =
          '<label>Shadow password<input type="password"></label>';
      </script>`);
  });
  await new Promise((resolve, reject) => {
    server.once("error", reject);
    server.listen(0, "127.0.0.1", resolve);
  });
  let port;
  try {
    await run(["open", fixture]);
    const first = state();
    port = first.value.port;
    assert.ok(Number.isInteger(first.value.pid));
    assert.ok(!first.profile.startsWith(`${root}${path.sep}`));
    assert.equal(statSync(first.statePath).mode & 0o777, 0o600);
    assert.equal(statSync(first.profile).mode & 0o777, 0o700);
    const preferences = JSON.parse(readFileSync(path.join(first.profile, "Default", "Preferences"), "utf8"));
    assert.equal(preferences.profile.credentials_enable_service, false);
    assert.equal(preferences.profile.password_manager_enabled, false);
    assert.equal(await portOpen(port), true);
    checks += 6;

    const reused = await run(["open", fixture]);
    assert.match(reused, /Reusing the open Chromium window/);
    assert.equal(state().value.pid, first.value.pid);
    checks += 1;

    const initial = await run(["look"]);
    assert.match(initial, /Console window fixture/);
    assert.match(initial, /Console fixture/);
    assert.ok(!initial.includes("fixture-password-value"));
    checks += 1;

    await run(["click", "Mark reviewed"]);
    assert.match(await run(["look"]), /Role click worked/);
    checks += 1;

    await run(["click", "Display name"]);
    await run(["type", "Ada Lovelace"]);
    assert.match(await run(["look"]), /Name: Ada Lovelace/);
    checks += 1;

    await run(["click", "Password"]);
    const refused = await run(["type", "not-for-the-agent"], 1);
    assert.match(refused, /Refusing to read or type into a password field/);
    assert.ok(!refused.includes("not-for-the-agent"));
    const afterPassword = await run(["look"]);
    assert.match(afterPassword, /Password length: 22/);
    assert.ok(!afterPassword.includes("fixture-password-value"));
    checks += 1;

    const input = path.join(temporary, "editor.json");
    writeFileSync(input, '{\n  "enabled": true,\n  "count": 2\n}\n');
    await run(["click", "Code editor"]);
    const editor = await run(["editor", input]);
    assert.match(editor, /\{"enabled":true,"count":2\}/);
    assert.ok(!editor.includes("old editor text"));
    checks += 1;

    await run(["click", "Terminal command"]);
    const terminal = await run(["term", "status --short"]);
    assert.match(terminal, /ran: status --short/);
    assert.match(terminal, /last: status --short/);
    checks += 1;

    const host = path.join(temporary, "host.html");
    const url = pathToFileURL(host).href;
    const child = `http://127.0.0.1:${server.address().port}`;
    const plain = `<title>Plain page</title><main><button onclick="this.textContent='Top clicked'">Shared action</button></main>`;
    writeFileSync(host, plain);
    await run(["go", url]);
    assert.equal(await run(["look"]), `${url}\nPlain page\nShared action\n`);
    assert.equal(await run(["click", "Shared action"]), "Clicked: Shared action\n");
    assert.equal(await run(["look"]), `${url}\nPlain page\nTop clicked\n`);
    checks += 1;

    writeFileSync(host, plain + `
      <iframe name="dialog" src="${child}/child"></iframe>
      <iframe name="other" srcdoc="<button onclick='this.textContent=456'>Duplicate</button>
        <label>Local password<input type='password'></label>"></iframe>
      <iframe id="denied" name="blocked" src="${child}/denied"></iframe>
      <button onclick="denied.focus()">Focus blocked</button>
      <button onclick="document.querySelector('iframe').focus()">Focus dialog</button>
      <button onclick="secret.focus()">Focus closed shadow</button>
      <div id="closedHost"></div>
      <script>
        const secret = document.createElement('input');
        secret.type = 'password';
        closedHost.attachShadow({mode:'closed'}).append(secret);
      </script>
      <span onclick="document.querySelector('main').append(' Host text clicked')">Prefer text</span>`);
    await run(["go", url]);
    const frames = await run(["look"]);
    assert.ok(frames.startsWith(`${url}\nPlain page\nShared action\n`));
    assert.ok(frames.includes(`[dialog] ${child}/child ---\nShared action`));
    assert.match(frames, /--- frame \d+ \[Nested pane\] about:srcdoc ---\nNested action/);
    assert.equal(frames.match(/Nested action\s+x+/)[0].length, 20000);
    assert.doesNotMatch(frames, /cut here|hidden-value/);
    assert.ok(frames.includes(`[blocked] ${child}/denied ---\n[unreadable: blocked or failed to load]`));
    checks += 1;

    assert.equal(await run(["click", "Shared action"]), "Clicked: Shared action\n");
    assert.equal(await run(["click", "Prefer text"]), "Clicked: Prefer text\n");
    const clicked = await run(["look"]);
    assert.match(clicked, /Top clicked/);
    assert.match(clicked, /Host text clicked/);
    assert.doesNotMatch(clicked, /Child clicked/);
    assert.match(await run(["click", "Apply in frame"]), /frame \d+ \[dialog\]/);
    assert.match(await run(["look"]), /Applied/);
    assert.match(await run(["click", "Nested action"]), /\[Nested pane\]/);
    assert.match(await run(["look"]), /\n123\n/);
    checks += 1;

    const duplicate = await run(["click", "Duplicate"], 1);
    assert.match(duplicate, /multiple frames/);
    assert.match(duplicate, /\[dialog\]/);
    assert.match(duplicate, /\[other\]/);
    assert.doesNotMatch(await run(["look"]), /Wrong click|\n456\n/);
    const missing = await run(["click", "Missing"], 1);
    assert.match(missing, /No role or visible text matched: Missing.*unreadable frames: .*\[blocked\]/);
    checks += 1;

    await run(["click", "Local password"]);
    assert.match(await run(["type", "private"], 1), /password field/);
    for (const field of ["Child password", "Shadow password"]) {
      await run(["click", field]);
      for (const args of [["type", "private"], ["editor", input], ["term", "private"]]) {
        const refusal = await run(args, 1);
        assert.match(refusal, /Refusing to read or type into a password field/);
        assert.doesNotMatch(refusal, /private|hidden-value/);
      }
    }
    assert.match(await run(["look"]), /Unchanged/);
    checks += 1;

    await run(["click", "Child note"]);
    await run(["type", "hello cross"]);
    assert.match(await run(["look"]), /hello cross/);
    await run(["click", "Child editor"]);
    assert.equal(await run(["editor", input]), editor);
    await run(["click", "Child terminal"]);
    assert.equal(await run(["term", "status"]), "ran status\n");
    checks += 1;

    // Chromium can leave activeElement on the explicitly focused sibling.
    await run(["click", "Focus dialog"]);
    await run(["click", "Local password"]);
    assert.match(await run(["type", "private"], 1), /could not be inspected|password field/);
    for (const field of ["Focus closed shadow", "Focus blocked"]) {
      await run(["click", field]);
      assert.match(await run(["type", "private"], 1), /could not be inspected/);
    }
    checks += 1;

    assert.match(await run(["go", "about:blank"]), /about:blank/);
    assert.match(await run(["go", fixture]), /Console window fixture/);
    checks += 1;

    const screenshot = path.join(temporary, "console.png");
    const shot = await run(["shot", screenshot]);
    assert.match(shot, /Screenshot:/);
    assert.equal(readFileSync(screenshot).subarray(0, 8).toString("hex"), "89504e470d0a1a0a");
    checks += 1;

    await run(["close"]);
    assert.equal(existsSync(first.statePath), false);
  } finally {
    try { await run(["close"]); } catch {}
    server.close();
    if (port) {
      assert.equal(await portOpen(port), false);
      checks += 1;
    }
  }
  console.log(`console window fixture: ${checks} checks passed`);
}

main().then(() => {
  rmSync(temporary, { recursive: true, force: true });
  process.exit(0);
}, (error) => {
  console.error(error.message);
  rmSync(temporary, { recursive: true, force: true });
  process.exit(1);
});
