// Fails when en.json and ko.json do not have exactly the same keys.
import { readFileSync } from "node:fs";

const flat = (obj, prefix = "") =>
  Object.entries(obj).flatMap(([k, v]) =>
    v && typeof v === "object" ? flat(v, `${prefix}${k}.`) : [`${prefix}${k}`],
  );

const en = new Set(flat(JSON.parse(readFileSync("messages/en.json", "utf8"))));
const ko = new Set(flat(JSON.parse(readFileSync("messages/ko.json", "utf8"))));
const missingInKo = [...en].filter((k) => !ko.has(k));
const missingInEn = [...ko].filter((k) => !en.has(k));

if (missingInKo.length || missingInEn.length) {
  if (missingInKo.length) console.error("Missing in ko.json:\n  " + missingInKo.join("\n  "));
  if (missingInEn.length) console.error("Missing in en.json:\n  " + missingInEn.join("\n  "));
  process.exit(1);
}
console.log(`messages OK (${en.size} keys in both languages)`);
