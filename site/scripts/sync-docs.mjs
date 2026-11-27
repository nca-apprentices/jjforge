// Copies the Markdown in /docs into site/docs/, which Zensical builds. The
// docs stay plain Markdown that reads well on GitHub, so this:
//
// - points a relative link that leaves docs at the file on GitHub, such
//   as ../contracts/proto/ -> https://github.com/nca-apprentices/jjforge/tree/main/contracts/proto/,
// - fails when a page is missing from the nav in zensical.toml, which lists
//   every page by hand. The ADR template is linked but stays out of the nav,
// - folds each requirement section of a spec page below its first
//   paragraph, so the page opens as an overview. The heading stays outside
//   the fold, so links and the table of contents still reach it.
import { mkdir, readdir, readFile, rm, writeFile } from "node:fs/promises";
import path from "node:path";

const GITHUB = "https://github.com/nca-apprentices/jjforge";
const ADR_TEMPLATE = "adr/0000-template.md";
const site = path.resolve(import.meta.dirname, "..");
const docs = path.resolve(site, "../docs");
const out = path.join(site, "docs");
const config = await readFile(path.join(site, "zensical.toml"), "utf8");

await rm(out, { recursive: true, force: true });

for (const file of await readdir(docs, { recursive: true })) {
  if (!file.endsWith(".md")) {
    continue;
  }

  if (file !== ADR_TEMPLATE && !config.includes(`"${file}"`)) {
    throw new Error(`${file}: add it to the nav in site/zensical.toml`);
  }

  const text = await readFile(path.join(docs, file), "utf8");
  const target = path.join(out, file);
  await mkdir(path.dirname(target), { recursive: true });
  const page = /^specs\/\d+-/.test(file) ? foldRequirements(text) : text;
  await writeFile(target, rewriteLinks(page, file));
}

// Puts the body of each `## Name (#n)` section, after its first paragraph,
// into a collapsed block of pymdownx.details, which needs the body indented
// by four spaces. The first paragraph says what the person gets, so the
// folded page still reads as an overview. A line in a code fence never ends
// a section.
function foldRequirements(text) {
  const lines = [];
  let state = "none";
  let fenced = false;
  for (const line of text.split("\n")) {
    if (line.startsWith("```")) {
      fenced = !fenced;
    }
    if (!fenced && line.startsWith("## ")) {
      state = /\(#\d+\)$/.test(line) ? "lead" : "none";
      lines.push(line);
      continue;
    }
    if (state === "lead" && line === "" && lines.at(-1) !== "" && !lines.at(-1).startsWith("## ")) {
      lines.push("", '??? note "Requirements"');
      state = "fold";
    }
    lines.push(state === "fold" && line !== "" ? `    ${line}` : line);
  }
  return lines.join("\n");
}

// Rewrites inline links and link reference definitions outside code fences.
function rewriteLinks(text, file) {
  return text
    .split(/(^```[\s\S]*?^```$)/m)
    .map((part) =>
      part.startsWith("```")
        ? part
        : part
            .replace(/\]\(([^)\s]+)/g, (_, link) => `](${resolve(link, file)}`)
            .replace(/^(\[[^\]]+\]:\s*)(\S+)/gm, (_, label, link) => label + resolve(link, file)),
    )
    .join("");
}

function resolve(link, file) {
  if (/^([a-z]+:|#|\/)/i.test(link)) {
    return link;
  }

  const inDocs = path.posix.normalize(path.posix.join(path.posix.dirname(file), link));
  if (!inDocs.startsWith("../")) {
    return link;
  }

  const inRepo = path.posix.join("docs", inDocs);
  const kind = link.endsWith("/") ? "tree" : "blob";
  return `${GITHUB}/${kind}/main/${inRepo}`;
}
