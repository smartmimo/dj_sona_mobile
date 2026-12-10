import 'dart:convert';
import 'package:auto_route/auto_route.dart';
import 'package:djsona_mobile/cubits/spotify_cubit/spotify_cubit.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

class SpotifyLoginWebview extends StatefulWidget {
  final SpotifyCubit cubit;
  final bool purgeSession;
  const SpotifyLoginWebview({super.key, required this.cubit, this.purgeSession = false});

  @override
  State<StatefulWidget> createState() => _SpotifyLoginWebviewState();
}

class _SpotifyLoginWebviewState extends State<SpotifyLoginWebview> {
  late final WebViewController controller;
  @override
  void initState() {
    super.initState();
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          // onProgress: (int progress) {
          //   // Update loading bar.
          // },
          onPageStarted: (String url) async {
            if (!url.contains("open.spotify.com")) return;

            final String jsCode = await _getJs();
            controller.runJavaScript(jsCode);
          },
          onPageFinished: (String url) async {},
          onHttpError: (HttpResponseError error) {},
          onWebResourceError: (WebResourceError error) {},
          onNavigationRequest: (NavigationRequest request) {
            return NavigationDecision.navigate;
          },
        ),
      )
      ..addJavaScriptChannel(
        'FlutterLog',
        onMessageReceived: (message) async {
          final data = jsonDecode(message.message);
          if (data["type"] == "ready") {
            widget.cubit.saveWebViewAuth(headers: data["data"]["headers"], requestPath: data["data"]["url"]).then((_) {
              widget.cubit.onLoginSuccess();
              if (context.mounted) {
                // ignore: use_build_context_synchronously
                AutoRouter.of(context).pop();
              }
            });

            // controller.runJavaScript(
            //   "getData(${jsonEncode(sha256Map)})",
            // );
          }
          // else if (data["type"] == "result") {
          //   _parseResults(data["data"]);
          // }
        },
      );

    if (widget.purgeSession) {
      clearWebViewData(controller).then((value) => startWebview());
    } else {
      startWebview();
    }
  }

  void startWebview() {
    controller.loadRequest(Uri.parse('https://accounts.spotify.com/en/login?continue=https%3A%2F%2Fopen.spotify.com%2F'));
  }

  Future<void> clearWebViewData(WebViewController controller) async {
    await controller.clearCache();
    await controller.clearLocalStorage();
    final cookieManager = WebViewCookieManager();
    await cookieManager.clearCookies();
  }

  Future<String> _getJs() {
    return rootBundle.loadString('assets/spotify_js.js');
  }

  @override
  Widget build(BuildContext context) {
    return WebViewWidget(controller: controller);
  }

  // void _parseResults(Map<String, dynamic> data) {
  //   final List<dynamic> payload = data["items"];

  //   final List<SpotifyEntry> parsed = payload.map((e) => SpotifyEntry.fromJson(e)).toList();
  //   widget.cubit.setEntities(parsed);
  //   AutoRouter.of(context).pop(parsed);
  // }
}
