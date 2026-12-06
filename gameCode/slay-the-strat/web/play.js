const play = document.getElementById("play");
const canvas = document.getElementById("canvas");
const cover = document.getElementById("cover");
const screen = document.getElementById("screen");
const player = screen.closest(".player");
const progress = document.getElementById("progress");
const status = document.getElementById("status");
const fullscreen = document.getElementById("fullscreen");
const pageTitle = document.title;

play.addEventListener("click", async () => {
  if (!globalThis.Engine || !Engine.isWebGLAvailable(2)) {
    status.textContent = "This browser cannot run the game. Try another browser or download the desktop build.";
    return;
  }

  play.hidden = true;
  progress.hidden = false;
  progress.removeAttribute("value");
  status.textContent = "Loading game…";
  canvas.hidden = false;

  try {
    const engine = new Engine(engineConfig);
    await engine.startGame({
      canvas,
      // Keep the backing buffer fixed; CSS fits it into the player.
      canvasResizePolicy: 0,
      focusCanvas: true,
      onProgress(loaded, total) {
        if (total > 0) progress.value = 100 * loaded / total;
      },
    });
    cover.hidden = true;
    document.title = pageTitle;
    fullscreen.disabled = false;
    canvas.focus();
  } catch (error) {
    console.error(error);
    canvas.hidden = true;
    progress.hidden = true;
    play.textContent = "Try again";
    play.hidden = false;
    status.textContent = "The game could not load. Check your connection and try again.";
  }
});

fullscreen.addEventListener("click", async () => {
  if (player.classList.contains("expanded")) {
    setExpanded(false);
    return;
  }
  if (!document.fullscreenEnabled) {
    setExpanded(true);
    return;
  }
  try {
    if (document.fullscreenElement === player) await document.exitFullscreen();
    else await player.requestFullscreen();
    canvas.focus();
  } catch (error) {
    if (!document.fullscreenElement) setExpanded(true);
  }
});

document.addEventListener("fullscreenchange", () => {
  fullscreen.textContent = document.fullscreenElement === player ? "Exit fullscreen" : "Fullscreen";
});

document.addEventListener("keydown", (event) => {
  if (event.key === "Escape" && player.classList.contains("expanded")) setExpanded(false);
}, true);

function setExpanded(expanded) {
  player.classList.toggle("expanded", expanded);
  fullscreen.textContent = expanded ? "Exit fullscreen" : "Fullscreen";
  canvas.focus();
}
