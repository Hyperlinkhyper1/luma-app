// Runs Stockfish (unmodified, in a Worker of its own) and passes UCI lines
// between it and luma. See ../../../lib/features/plugins/installed/
// chess_analysis/engine/web_uci_transport.dart.
(() => {
  const webview2 = window.chrome && window.chrome.webview;

  const send = (line) => {
    if (webview2) webview2.postMessage(line);
    else window.flutter_inappwebview.callHandler('uci', line);
  };

  const start = () => {
    const worker = new Worker('stockfish-19-lite-single.js');
    worker.onmessage = (event) => send(String(event.data));
    worker.onerror = (event) => send('luma-error ' + (event.message || ''));
    window.lumaUci = (command) => worker.postMessage(command);
    send('luma-ready');
  };

  if (webview2 || (window.flutter_inappwebview && window.flutter_inappwebview.callHandler)) start();
  else window.addEventListener('flutterInAppWebViewPlatformReady', start, { once: true });
})();
