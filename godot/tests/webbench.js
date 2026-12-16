// Frame cost of the web build. Paste into the page's console (or the Browser pane's javascript_tool) once the game is being played.
// A hidden or covered page only gets about one animation frame a second, so counting frames there says nothing. This runs the game's
// loop without waiting for the browser's frame signal for 25 s and times its work: cpu = Godot's whole frame (script, physics, draw
// calls), gpu = the wait for the card to finish afterwards. One row per 5 s. Compare fps and cpu + gpu between builds.
// CAREFUL: cpu also holds any wait for the card INSIDE the frame, so a big cpu does not prove the processor is the limit. Before the SCISSOR_TEST fix
// (export_presets.cfg) it read cpu 70 / gpu 3 ms while the card was really busy for 55-60 ms (measured with timer queries, ?bench=1).
// Town square, new game, Intel UHD (so Low), 2026-12-16: 13.5 fps before that build, about 20 after (cpu 14, gpu 35 ms).
await new Promise(res => {
	const gl = document.querySelector('canvas').getContext('webgl2'), px = new Uint8Array(4);
	const orig = window.requestAnimationFrame.bind(window), ch = new MessageChannel();
	let q = [], cpu = [], gpu = [], i = 0;
	const marks = [];
	ch.port1.onmessage = () => {
		const l = q; q = [];
		for (const cb of l) {
			const a = performance.now(); cb(a);
			const b = performance.now(); gl.readPixels(0, 0, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, px);
			cpu.push(b - a); gpu.push(performance.now() - b);
		}
	};
	window.requestAnimationFrame = cb => { q.push(cb); ch.port2.postMessage(0); return 1; };
	const p = (t, k) => { t = [...t].sort((x, y) => x - y); return +(t[Math.floor(t.length * k)] || 0).toFixed(1); };
	const iv = setInterval(() => {
		marks.push({ s: ++i * 5, fps: +(cpu.length / 5).toFixed(1), cpuMed: p(cpu, .5), cpu95: p(cpu, .95), gpuMed: p(gpu, .5), gpu95: p(gpu, .95) });
		cpu = []; gpu = [];
		if (i >= 5) { clearInterval(iv); window.requestAnimationFrame = orig; const l = q; q = []; l.forEach(orig); res(marks); }
	}, 5000);
})
