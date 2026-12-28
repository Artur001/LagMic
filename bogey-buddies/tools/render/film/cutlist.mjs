// The film in one list: which cut of which scene comes when, for how many beats of the music, and which words go over it.

export const SCENES = ["cannon", "cow", "ski", "mirror", "loop", "party", "devices", "podium", "title"];

// beats: fewer than the scene has recorded, if wanted. screens: which recording runs on which device. crowd: sounds of the spectators
// on top of what the game plays.
export const FILM = [
	{ scene: "cannon", cut: "boom" },
	{ scene: "cannon", cut: "splash" },
	{ scene: "cow", cut: "feed" },
	{ scene: "cow", cut: "moo" },
	{ scene: "ski", cut: "jump" },
	{ scene: "ski", cut: "snow" },
	{ scene: "mirror", cut: "in" },
	{ scene: "mirror", cut: "out" },
	{ scene: "loop", cut: "loop" },
	{ scene: "loop", cut: "ace" },
	{ scene: "party", cut: "swap", caption: { text: "Prank your friends!", from: 0.25 } },
	{ scene: "party", cut: "miss" },
	{
		scene: "devices",
		cut: "together",
		screens: { tv: "together_leo", laptop: "together_mia", phone: "together_zoe" },
		caption: { text: "Phone, TV or laptop!", from: 0.2, y: 640, size: 58 },
	},
	{
		scene: "podium",
		cut: "winners",
		crowd: [
			{ name: "cheer", at: 0.05, volume: 0.7 },
			{ name: "clap_big", at: 0.6, volume: 0.6 },
		],
	},
	{ scene: "title", cut: "title", title: { text: "Grab your friends!", from: 0.12 } },
];

// Bars of audio/out/music_podium.ogg (1.875 s each) in the order in which they are played.
export const MUSIC = [
	{ bar: 36, bars: 8 },
	{ bar: 32, bars: 8 },
];

// The part of the film that becomes docs/pictures/play.gif.
export const GIF = { from: "boom", seconds: 5.6, fps: 15, colors: 128 };
