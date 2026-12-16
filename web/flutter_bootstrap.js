{{flutter_js}}
{{flutter_build_config}}

// Optional desktop preview. Give Flutter real layout constraints, not a CSS
// transform, so gestures and embedded scene views use the same coordinates.
const previewRatio = new URLSearchParams(location.search).get('ratio');
const previewMatch = /^(\d{1,4}):(\d{1,4})$/.exec(previewRatio);
const previewConfig = {};
if (previewMatch && +previewMatch[1] && +previewMatch[2]) {
  let ratio = Number(previewMatch[1]) / Number(previewMatch[2]);
  const host = document.createElement('div');
  document.body.style.cssText = 'margin:0;background:#17191d;overflow:hidden';
  host.style.cssText = 'position:absolute;inset:0;margin:auto;overflow:hidden';
  function orientPreview(landscape) {
    if ((ratio > 1) !== landscape) ratio = 1 / ratio;
    host.style.width = 'min(100vw,' + (100 * ratio) + 'vh)';
    host.style.height = 'min(100vh,' + (100 / ratio) + 'vw)';
  }
  orientPreview(ratio > 1);
  window.addEventListener('yoran-landscape', () => orientPreview(true));
  window.addEventListener('yoran-portrait', () => orientPreview(false));
  window.addEventListener('keydown', (event) => {
    if (event.altKey && event.code === 'KeyR' && !event.repeat) {
      event.preventDefault();
      orientPreview(ratio < 1);
    }
  }, true);
  document.body.appendChild(host);
  previewConfig.hostElement = host;
}
_flutter.loader.load({config: previewConfig});
