import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { runInNewContext } from "node:vm";

// CloudFront Functions can't export anything, so load the file the way CloudFront does.
const source = readFileSync(new URL("./index-rewrite.js", import.meta.url), "utf8");
const handler = runInNewContext(`${source}; handler`);
const run = (uri, querystring = {}) => handler({ request: { uri, querystring } });
const location = (response) => response.headers.location.value;

test("a folder serves its index file", () => {
  assert.equal(run("/").uri, "/index.html");
  assert.equal(run("/about/").uri, "/about/index.html");
});

test("files are left alone", () => {
  assert.equal(run("/images/a.webp").uri, "/images/a.webp");
});

test("a page without a slash redirects, keeping the query string", () => {
  assert.equal(run("/about").statusCode, 301);
  assert.equal(location(run("/about")), "/about/");
  const query = { a: { value: "1" }, b: { value: "2", multiValue: [{ value: "2" }, { value: "3" }] }, c: { value: "" } };
  assert.equal(location(run("/about", query)), "/about/?a=1&b=2&b=3&c");
});

test("it never redirects to another site", () => {
  for (const uri of ["//evil.example/page", "///evil.example/page", "/\\evil.example/page", "\\\\evil.example/page"]) {
    assert.equal(location(run(uri)), "/evil.example/page/", uri);
  }
});
