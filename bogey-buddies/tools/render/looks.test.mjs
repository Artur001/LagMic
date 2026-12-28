// Runs without a browser: node --test tools/render/

import assert from "node:assert/strict";
import { test } from "node:test";

import { Content } from "./lib/content.mjs";
import { buildJob } from "./lib/jobs.mjs";

const content = new Content();
const [painted] = Object.entries(content.looks).find(([, look]) => look.texture && !look.transparency);

function looksOf(...names) {
	const world = { parts: [], meshes: names.map((look) => ({ look })) };
	return buildJob(content, [{ world, views: [] }], { lighting: {} }).looks;
}

test("a textured part that the game has faded is drawn faded", () => {
	const looks = looksOf(painted, `${painted}@0.60`);
	assert.equal(looks[painted].transparency, 0);
	assert.equal(looks[`${painted}@0.60`].transparency, 0.6);
	assert.deepEqual(looks[`${painted}@0.60`].maps, looks[painted].maps, "with the same pictures");
});

test("a look that is clear by itself does not get more solid", () => {
	const [glass, { transparency }] = Object.entries(content.looks).find(([, look]) => look.transparency > 0.1);
	assert.equal(looksOf(`${glass}@0.05`)[`${glass}@0.05`].transparency, transparency);
});
