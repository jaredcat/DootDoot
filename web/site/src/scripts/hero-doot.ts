const SOUND_URL = "/sounds/doot_click.mp3";
const SPLIT_AT_SECONDS = 0.13;
const FIRST_BEAT_MS = 130;
const SECOND_BEAT_MS = 200;
const RELEASE_MS = SECOND_BEAT_MS;
const LEFT_DRAW_MS = FIRST_BEAT_MS;
const RIGHT_DRAW_MS = SECOND_BEAT_MS;
const CHECK_FADE_MS = 120;

const sound = {
	context: undefined as AudioContext | undefined,
	buffer: undefined as AudioBuffer | undefined,
	load: undefined as Promise<void> | undefined,
};

function hasReducedMotion(): boolean {
	return globalThis.matchMedia("(prefers-reduced-motion: reduce)").matches;
}

async function ensureSound(): Promise<void> {
	if (sound.buffer !== undefined) {
		return;
	}
	sound.load ??= (async () => {
		sound.context ??= new AudioContext();
		const response = await fetch(SOUND_URL);
		const data = await response.arrayBuffer();
		sound.buffer = await sound.context.decodeAudioData(data);
	})();
	await sound.load;
}

async function unlockAudio(): Promise<void> {
	await ensureSound();
	if (sound.context?.state === "suspended") {
		await sound.context.resume();
	}
}

function playSlice(startSeconds: number, endSeconds?: number): void {
	if (sound.context === undefined || sound.buffer === undefined) {
		return;
	}
	const source = sound.context.createBufferSource();
	source.buffer = sound.buffer;
	source.connect(sound.context.destination);
	const stopAt = endSeconds ?? sound.buffer.duration;
	source.start(0, startSeconds, Math.max(0, stopAt - startSeconds));
}

function asStroke(element: Element | null): SVGGeometryElement | undefined {
	if (element instanceof SVGGeometryElement) {
		return element;
	}
	return undefined;
}

function readOffset(path: SVGGeometryElement): number {
	return Number(getComputedStyle(path).strokeDashoffset.replace(/px$/u, ""));
}

function showStroke(path: SVGGeometryElement, length: number): void {
	path.style.strokeDasharray = String(length);
	path.style.strokeDashoffset = "0";
}

function hideStroke(path: SVGGeometryElement, length: number): void {
	path.style.strokeDasharray = String(length);
	path.style.strokeDashoffset = String(length);
}

function stopStrokeAnimation(path: SVGGeometryElement): void {
	const offset = getComputedStyle(path).strokeDashoffset;
	for (const animation of path.getAnimations()) {
		animation.cancel();
	}
	path.style.strokeDashoffset = offset;
}

async function didFinishOffsetDraw(
	path: SVGGeometryElement,
	toOffset: number,
	durationMs: number,
): Promise<boolean> {
	const fromOffset = readOffset(path);
	path.style.strokeDashoffset = String(fromOffset);
	const animation = path.animate(
		[{ strokeDashoffset: fromOffset }, { strokeDashoffset: toOffset }],
		{ duration: durationMs, easing: "linear", fill: "forwards" },
	);
	try {
		await animation.finished;
		animation.cancel();
		path.style.strokeDashoffset = String(toOffset);
		return true;
	} catch {
		return false;
	}
}

function bindDootTarget(target: Element): void {
	let isPressed = false;
	let releaseTimer: ReturnType<typeof setTimeout> | undefined;
	let secondBeatTimer: ReturnType<typeof setTimeout> | undefined;
	let cycle = Promise.resolve();
	const checkStroke = asStroke(target.querySelector(".mark__check"));
	const leftGuide = asStroke(target.querySelector(".mark__check-left"));
	const logoFace = target.querySelector(".mark__logo-face");
	const checkLength = checkStroke?.getTotalLength() ?? 0;
	const leftLength = leftGuide?.getTotalLength() ?? 0;
	const leftRemain = Math.max(0, checkLength - leftLength);
	const hasCheckReset =
		(target instanceof HTMLElement || target instanceof SVGElement) &&
		target.dataset.checkReset !== undefined;
	let beatId = 0;
	let firstBeatEndsAt = 0;
	let hasLeftDrawn = false;
	let hasSecondStarted = false;
	let hasRightStarted = false;

	if (checkStroke !== undefined) {
		if (hasCheckReset) {
			hideStroke(checkStroke, checkLength);
		} else {
			showStroke(checkStroke, checkLength);
		}
	}

	const showCheckStroke = (): void => {
		if (logoFace instanceof SVGElement || logoFace instanceof HTMLElement) {
			logoFace.style.opacity = "1";
			return;
		}
		if (checkStroke === undefined) {
			return;
		}
		checkStroke.style.opacity = "1";
	};

	const hideLogoFace = (): void => {
		if (logoFace instanceof SVGElement || logoFace instanceof HTMLElement) {
			for (const animation of logoFace.getAnimations()) {
				animation.cancel();
			}
			logoFace.style.opacity = "";
			return;
		}
		if (checkStroke === undefined) {
			return;
		}
		checkStroke.style.opacity = "";
	};

	const setPressed = (isDown: boolean): void => {
		target.classList.toggle("is-pressed", isDown);
		if (isDown) {
			target.classList.remove("is-releasing");
		}
	};

	const clearReleaseTimer = (): void => {
		if (releaseTimer === undefined) {
			return;
		}

		globalThis.clearTimeout(releaseTimer);
		releaseTimer = undefined;
	};

	const clearSecondBeatTimer = (): void => {
		if (secondBeatTimer === undefined) {
			return;
		}

		globalThis.clearTimeout(secondBeatTimer);
		secondBeatTimer = undefined;
	};

	const fadeCheckThenSnap = async (id: number): Promise<void> => {
		if (checkStroke === undefined || id !== beatId) {
			return;
		}
		checkStroke.style.opacity = "1";
		const animation = checkStroke.animate([{ opacity: 1 }, { opacity: 0 }], {
			duration: CHECK_FADE_MS,
			easing: "ease-out",
			fill: "forwards",
		});
		try {
			await animation.finished;
			if (id !== beatId) {
				return;
			}
			animation.cancel();
			hideStroke(checkStroke, checkLength);
			checkStroke.style.opacity = "";
			hideLogoFace();
		} catch {
			return;
		}
	};

	const startRightDraw = async (id: number): Promise<void> => {
		if (
			checkStroke === undefined ||
			id !== beatId ||
			!hasLeftDrawn ||
			hasRightStarted
		) {
			return;
		}
		hasRightStarted = true;
		const hasCompleted = await didFinishOffsetDraw(
			checkStroke,
			0,
			RIGHT_DRAW_MS,
		);
		if (!hasCompleted || id !== beatId) {
			return;
		}
		if (hasCheckReset) {
			await fadeCheckThenSnap(id);
		}
	};

	const startLeftDraw = async (id: number): Promise<void> => {
		if (checkStroke === undefined || id !== beatId) {
			return;
		}
		showCheckStroke();
		const hasCompleted = await didFinishOffsetDraw(
			checkStroke,
			leftRemain,
			LEFT_DRAW_MS,
		);
		if (!hasCompleted || id !== beatId) {
			return;
		}
		hasLeftDrawn = true;
		if (hasSecondStarted) {
			await startRightDraw(id);
		}
	};

	const resetCheckDraw = (): void => {
		if (checkStroke === undefined) {
			return;
		}
		beatId += 1;
		hasLeftDrawn = false;
		hasSecondStarted = false;
		hasRightStarted = false;
		hideLogoFace();
		for (const animation of checkStroke.getAnimations()) {
			animation.cancel();
		}
		checkStroke.style.opacity = "";
		stopStrokeAnimation(checkStroke);
		hideStroke(checkStroke, checkLength);
		if (hasCheckReset) {
			if (logoFace instanceof SVGElement || logoFace instanceof HTMLElement) {
				logoFace.style.opacity = "0";
			} else {
				checkStroke.style.opacity = "0";
			}
		}
	};

	const startSecondBeat = (id: number): void => {
		if (id !== beatId) {
			return;
		}

		setPressed(false);
		cycle = (async () => {
			await cycle;
			await unlockAudio();
			playSlice(SPLIT_AT_SECONDS);
		})();
		if (hasReducedMotion()) {
			return;
		}

		hasSecondStarted = true;
		if (hasLeftDrawn) {
			void startRightDraw(id);
		}
		target.classList.add("is-releasing");
		releaseTimer = globalThis.setTimeout(() => {
			target.classList.remove("is-releasing");
			releaseTimer = undefined;
		}, RELEASE_MS);
	};

	const press = (): void => {
		if (isPressed) {
			return;
		}
		isPressed = true;
		clearReleaseTimer();
		clearSecondBeatTimer();
		setPressed(true);
		firstBeatEndsAt = performance.now() + FIRST_BEAT_MS;
		if (hasReducedMotion()) {
			beatId += 1;
		} else {
			resetCheckDraw();
			void startLeftDraw(beatId);
		}
		cycle = (async () => {
			await unlockAudio();
			playSlice(0, SPLIT_AT_SECONDS);
		})();
	};

	const release = (): void => {
		if (!isPressed) {
			return;
		}
		isPressed = false;
		const id = beatId;
		const waitMsRemaining = Math.max(0, firstBeatEndsAt - performance.now());
		if (waitMsRemaining === 0) {
			startSecondBeat(id);
			return;
		}

		secondBeatTimer = globalThis.setTimeout(() => {
			secondBeatTimer = undefined;
			startSecondBeat(id);
		}, waitMsRemaining);
	};

	target.addEventListener("pointerdown", (event) => {
		if (!(event instanceof PointerEvent) || event.button !== 0) {
			return;
		}
		try {
			target.setPointerCapture(event.pointerId);
		} catch {
			// Ignore capture failures so a press still plays if the pointer is already gone.
		}
		press();
	});
	target.addEventListener("pointerup", release);
	target.addEventListener("pointercancel", release);
	target.addEventListener("keydown", (event) => {
		if (!(event instanceof KeyboardEvent)) {
			return;
		}
		if (event.repeat || (event.key !== " " && event.key !== "Enter")) {
			return;
		}
		event.preventDefault();
		press();
	});
	target.addEventListener("keyup", (event) => {
		if (!(event instanceof KeyboardEvent)) {
			return;
		}
		if (event.key !== " " && event.key !== "Enter") {
			return;
		}
		event.preventDefault();
		release();
	});
}

export function bindHeroDoot(): void {
	void ensureSound();
	for (const target of document.querySelectorAll("[data-hero-doot]")) {
		bindDootTarget(target);
	}
}
