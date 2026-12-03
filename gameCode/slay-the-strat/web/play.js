const play = document.getElementById("play");
const canvas = document.getElementById("canvas");
const cover = document.getElementById("cover");
const screen = document.getElementById("screen");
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
      canvasResizePolicy: 1,
      focusCanvas: true,
      onProgress(loaded, total) {
        if (total > 0) progress.value = 100 * loaded / total;
      },
    });
    cover.hidden = true;
    document.title = pageTitle;
    fullscreen.disabled = !document.fullscreenEnabled;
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
  try {
    if (document.fullscreenElement) await document.exitFullscreen();
    else await screen.requestFullscreen();
    canvas.focus();
  } catch (error) {
    console.warn("Could not change fullscreen mode", error);
  }
});

document.addEventListener("fullscreenchange", () => {
  fullscreen.textContent = document.fullscreenElement ? "Exit fullscreen" : "Fullscreen";
});
