import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  WebViewController? _controller;
  bool _isLoading = true;

  static const String _propertyId = '6b0c38e0ba62143cabf6c73f';
  static const String _widgetId = '1k8jrsbth';
  static final Uri _chatUri = Uri.parse('https://tawk.to/chat/$_propertyId/$_widgetId?layout=modern');

  @override
  void initState() {
    super.initState();
    // Di web tidak ada WebView: chat dibuka di tab baru
    if (kIsWeb) return;
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            setState(() => _isLoading = false);
          },
        ),
      )
      ..loadRequest(_chatUri);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hubungi Kami'),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
      ),
      body: kIsWeb
          ? Center(
              child: ElevatedButton.icon(
                onPressed: () => launchUrl(_chatUri, webOnlyWindowName: '_blank'),
                icon: const Icon(Icons.chat_bubble_outline),
                label: const Text('Buka chat'),
              ),
            )
          : Stack(
              children: [
                WebViewWidget(controller: _controller!),
                if (_isLoading)
                  const Center(
                    child: CircularProgressIndicator(),
                  ),
              ],
            ),
    );
  }
}
