import 'dart:io';

import 'package:flutter/services.dart';
import 'package:lichess_mobile/src/utils/navigation.dart';
import 'package:lichess_mobile/src/utils/studio_store.dart';
import 'package:lichess_mobile/src/widgets/platform.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

class InAppWebViewController {
  MethodChannel? _channel;
  void Function(int progress)? onProgress;
  void Function(String url, String title, bool canBack, bool canForward)? onPageFinished;
  void Function(String message)? onError;

  void _attach(int viewId) {
    _channel = MethodChannel('mobile.lichess.org/webview_$viewId');
    _channel?.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onProgress':
          onProgress?.call((call.arguments as int?) ?? 0);
        case 'onPageFinished':
          final map = Map<String, dynamic>.from(call.arguments as Map? ?? {});
          onPageFinished?.call(
            map['url'] as String? ?? '',
            map['title'] as String? ?? '',
            map['canGoBack'] as bool? ?? false,
            map['canGoForward'] as bool? ?? false,
          );
        case 'onError':
          onError?.call(call.arguments as String? ?? 'Failed to load page');
      }
    });
  }

  Future<void> loadUrl(String url) async {
    await _channel?.invokeMethod<void>('loadUrl', {'url': url});
  }

  Future<void> reload() async {
    await _channel?.invokeMethod<void>('reload');
  }

  Future<bool> goBack() async {
    return (await _channel?.invokeMethod<bool>('goBack')) ?? false;
  }

  Future<bool> goForward() async {
    return (await _channel?.invokeMethod<bool>('goForward')) ?? false;
  }
}

/// Reusable hardware-accelerated native Android WebView keeping videos & Lichess web pages inside the app.
class InAppWebViewWidget extends StatelessWidget {
  const InAppWebViewWidget({
    required this.controller,
    this.initialUrl,
    this.initialHtml,
    this.baseUrl,
    super.key,
  });

  final InAppWebViewController controller;
  final String? initialUrl;
  final String? initialHtml;
  final String? baseUrl;

  @override
  Widget build(BuildContext context) {
    if (!Platform.isAndroid) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.play_circle_outline, size: 48),
              const SizedBox(height: 12),
              const Text('In-app WebView player is built for Android.'),
              if (initialUrl != null && initialUrl!.isNotEmpty) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Open Link'),
                  onPressed: () => launchUrl(Uri.parse(initialUrl!), mode: LaunchMode.inAppBrowserView),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return AndroidView(
      viewType: 'mobile.lichess.org/in_app_webview',
      creationParams: <String, dynamic>{
        'url': initialUrl ?? '',
        'html': initialHtml ?? '',
        'baseUrl': baseUrl ?? 'https://www.youtube-nocookie.com',
      },
      creationParamsCodec: const StandardMessageCodec(),
      onPlatformViewCreated: controller._attach,
    );
  }
}

/// Full in-app browser screen for live `lichess.org/video` or any Lichess page without leaving the app.
class InAppWebViewScreen extends StatefulWidget {
  const InAppWebViewScreen({required this.title, required this.url, super.key});

  final String title;
  final String url;

  static Route<dynamic> buildRoute({required String title, required String url}) {
    return buildScreenRoute(screen: InAppWebViewScreen(title: title, url: url));
  }

  @override
  State<InAppWebViewScreen> createState() => _InAppWebViewScreenState();
}

class _InAppWebViewScreenState extends State<InAppWebViewScreen> {
  final _ctrl = InAppWebViewController();
  int _progress = 0;
  String? _error;
  bool _canBack = false;

  @override
  void initState() {
    super.initState();
    _ctrl.onProgress = (p) {
      if (mounted) setState(() => _progress = p);
    };
    _ctrl.onPageFinished = (_, _, canBack, _) {
      if (mounted) {
        setState(() {
          _canBack = canBack;
          _error = null;
        });
      }
    };
    _ctrl.onError = (msg) {
      if (mounted) setState(() => _error = msg);
    };
  }

  @override
  Widget build(BuildContext context) {
    return PlatformScaffold(
      appBar: PlatformAppBar(
        title: Text(widget.title),
        actions: [
          if (_canBack)
            IconButton(
              icon: const Icon(Icons.arrow_back),
              tooltip: 'Back',
              onPressed: () => _ctrl.goBack(),
            ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Reload',
            onPressed: () {
              setState(() => _error = null);
              _ctrl.reload();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          if (_progress > 0 && _progress < 100)
            LinearProgressIndicator(value: _progress / 100.0, minHeight: 2.5),
          Expanded(
            child: Stack(
              children: [
                InAppWebViewWidget(controller: _ctrl, initialUrl: widget.url),
                if (_error != null)
                  Container(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.wifi_off_rounded, size: 42, color: Colors.orange),
                        const SizedBox(height: 12),
                        Text('Unable to load page', style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 6),
                        Text(_error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry'),
                          onPressed: () {
                            setState(() => _error = null);
                            _ctrl.reload();
                          },
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Dedicated in-app YouTube video player — plays directly inside Lichess Mobile with fullscreen support.
class InAppVideoPlayerScreen extends StatefulWidget {
  const InAppVideoPlayerScreen({
    required this.videoId,
    required this.youtubeId,
    required this.title,
    required this.channel,
    required this.category,
    required this.summary,
    required this.lichessTag,
    super.key,
  });

  final String videoId;
  final String youtubeId;
  final String title;
  final String channel;
  final String category;
  final String summary;
  final String lichessTag;

  static Route<dynamic> buildRoute({
    required String videoId,
    required String youtubeId,
    required String title,
    required String channel,
    required String category,
    required String summary,
    required String lichessTag,
  }) {
    return buildScreenRoute(
      screen: InAppVideoPlayerScreen(
        videoId: videoId,
        youtubeId: youtubeId,
        title: title,
        channel: channel,
        category: category,
        summary: summary,
        lichessTag: lichessTag,
      ),
    );
  }

  @override
  State<InAppVideoPlayerScreen> createState() => _InAppVideoPlayerScreenState();
}

class _InAppVideoPlayerScreenState extends State<InAppVideoPlayerScreen> {
  final _ctrl = InAppWebViewController();
  int _progress = 0;
  bool _saved = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    StudioStore.getSavedVideos().then((ids) {
      if (mounted) setState(() => _saved = ids.contains(widget.videoId));
    });
    _ctrl.onProgress = (p) {
      if (mounted) setState(() => _progress = p);
    };
    _ctrl.onError = (msg) {
      if (mounted) setState(() => _error = msg);
    };
    _ctrl.onPageFinished = (_, _, _, _) {
      if (mounted && _error != null) setState(() => _error = null);
    };
  }

  String _buildPlayerHtml() {
    final safeId = widget.youtubeId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    return '''
<!doctype html>
<html>
  <head>
    <meta name="viewport" content="width=device-width,initial-scale=1.0,maximum-scale=1.0,user-scalable=no">
    <style>
      html,body{margin:0;padding:0;width:100%;height:100%;background:#000;overflow:hidden;}
      iframe{position:absolute;inset:0;width:100%;height:100%;border:0;}
    </style>
  </head>
  <body>
    <iframe
      src="https://www.youtube-nocookie.com/embed/$safeId?autoplay=1&playsinline=1&rel=0&modestbranding=1&fs=1"
      allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; fullscreen"
      allowfullscreen>
    </iframe>
  </body>
</html>
''';
  }

  @override
  Widget build(BuildContext context) {
    return PlatformScaffold(
      appBar: PlatformAppBar(
        title: Text(widget.channel),
        actions: [
          IconButton(
            tooltip: _saved ? 'Remove bookmark' : 'Save video',
            icon: Icon(_saved ? Icons.bookmark : Icons.bookmark_border),
            onPressed: () async {
              final next = await StudioStore.toggleSavedVideo(widget.videoId);
              if (mounted) setState(() => _saved = next.contains(widget.videoId));
            },
          ),
          IconButton(
            tooltip: 'Reload player',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(() => _error = null);
              _ctrl.reload();
            },
          ),
        ],
      ),
      body: ListView(
        children: [
          if (_progress > 0 && _progress < 100)
            LinearProgressIndicator(value: _progress / 100.0, minHeight: 2.5),
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              children: [
                InAppWebViewWidget(
                  controller: _ctrl,
                  initialHtml: _buildPlayerHtml(),
                  baseUrl: 'https://www.youtube-nocookie.com',
                ),
                if (_error != null)
                  Container(
                    color: Colors.black,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Video stream could not load.',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry In-App'),
                          onPressed: () {
                            setState(() => _error = null);
                            _ctrl.reload();
                          },
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  '${widget.channel} · ${widget.category}',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF3692E7), fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                Text(widget.summary, style: const TextStyle(fontSize: 13.5, height: 1.45)),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      icon: const Icon(Icons.video_library_outlined, size: 18),
                      label: const Text('More on Lichess Video (In-App)'),
                      onPressed: () {
                        Navigator.of(context).push(
                          InAppWebViewScreen.buildRoute(
                            title: 'Lichess Video · ${widget.category}',
                            url: 'https://lichess.org/video?tags=${widget.lichessTag}',
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
