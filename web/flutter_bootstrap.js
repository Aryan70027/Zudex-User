{{flutter_js}}
{{flutter_build_config}}

_flutter.loader.load({
  config: {
    renderer: 'canvaskit',
    useLocalCanvasKit: true,
  },
  // Prevent stale service worker cache causing startup loops on iOS webviews.
  serviceWorkerSettings: {
    serviceWorkerVersion: null,
  },
});
