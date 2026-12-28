// Reads command lines: `--name value`, `--name=value` and bare words. Unknown options are errors, so that typing mistakes
// do not silently produce the wrong picture.

export class UsageError extends Error {}

// kinds: option name -> "text" | "number" | "flag" | "list"
export function parseArguments(argv, kinds) {
	const options = {};
	const words = [];
	for (let i = 0; i < argv.length; i++) {
		const word = argv[i];
		if (!word.startsWith("--")) {
			words.push(word);
			continue;
		}
		const [name, inline] = word.slice(2).split(/=(.*)/s);
		const kind = kinds[name];
		if (!kind) throw new UsageError(`unknown option --${name} (known: ${Object.keys(kinds).map((k) => `--${k}`).join(" ")})`);
		if (kind === "flag") {
			options[name] = true;
			continue;
		}
		const value = inline ?? argv[++i];
		if (value === undefined) throw new UsageError(`--${name} needs a value`);
		if (kind === "number") {
			options[name] = Number(value);
			if (!Number.isFinite(options[name])) throw new UsageError(`--${name} needs a number, got "${value}"`);
		} else {
			options[name] = kind === "list" ? value.split(",").filter(Boolean) : value;
		}
	}
	return { options, words };
}

export function parseSize(text, fallback = [1280, 720]) {
	if (!text) return fallback;
	const match = /^(\d+)x(\d+)$/.exec(text);
	if (!match) throw new UsageError(`--size looks like 1280x720, got "${text}"`);
	return [Number(match[1]), Number(match[2])];
}
