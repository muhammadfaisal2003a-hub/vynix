import 'dart:async';
import 'dart:io';

/// Local HTTP proxy on 127.0.0.1 bridging YouTube/Innertube streams to ExoPlayer
/// with exact User-Agent headers, HTTP->HTTPS upgrade, and byte-range seeking.
class LocalAudioProxyServer {
  HttpServer? _server;
  final HttpClient _httpClient = HttpClient()
    ..autoUncompress = false
    ..connectionTimeout = const Duration(seconds: 15);

  Future<void> start() async {
    if (_server != null) return;
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen(_handleRequest);
  }

  Future<String> buildProxyUrl(
    String streamUrl, {
    String? userAgent,
  }) async {
    await start();
    final secureUrl = streamUrl.startsWith('http://')
        ? streamUrl.replaceFirst('http://', 'https://')
        : streamUrl;
    final query = <String, String>{
      'url': secureUrl,
      if (userAgent != null && userAgent.isNotEmpty) 'ua': userAgent,
    };
    return Uri(
      scheme: 'http',
      host: '127.0.0.1',
      port: _server!.port,
      path: '/stream',
      queryParameters: query,
    ).toString();
  }

  Future<void> _handleRequest(HttpRequest request) async {
    if (request.uri.path != '/stream') {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }

    final rawUrl = request.uri.queryParameters['url'];
    if (rawUrl == null || rawUrl.isEmpty) {
      request.response.statusCode = HttpStatus.badRequest;
      await request.response.close();
      return;
    }

    final targetUrl = rawUrl.startsWith('http://')
        ? rawUrl.replaceFirst('http://', 'https://')
        : rawUrl;
    final ua = request.uri.queryParameters['ua'];

    try {
      final upstreamUri = Uri.parse(targetUrl);
      final upstreamReq = request.method.toUpperCase() == 'HEAD'
          ? await _httpClient.headUrl(upstreamUri)
          : await _httpClient.getUrl(upstreamUri);

      if (ua != null && ua.isNotEmpty) {
        upstreamReq.headers.set(HttpHeaders.userAgentHeader, ua);
      }

      final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
      if (rangeHeader != null && rangeHeader.isNotEmpty) {
        upstreamReq.headers.set(HttpHeaders.rangeHeader, rangeHeader);
      }

      final upstreamResp = await upstreamReq.close();
      request.response.statusCode = upstreamResp.statusCode;

      final contentType = upstreamResp.headers.contentType;
      if (contentType != null) {
        request.response.headers.contentType = contentType;
      } else {
        request.response.headers.set(HttpHeaders.contentTypeHeader, 'audio/mp4');
      }

      final contentLength =
          upstreamResp.headers.value(HttpHeaders.contentLengthHeader);
      if (contentLength != null) {
        request.response.headers
            .set(HttpHeaders.contentLengthHeader, contentLength);
      }

      final contentRange =
          upstreamResp.headers.value(HttpHeaders.contentRangeHeader);
      if (contentRange != null) {
        request.response.headers
            .set(HttpHeaders.contentRangeHeader, contentRange);
      }

      final acceptRanges =
          upstreamResp.headers.value(HttpHeaders.acceptRangesHeader);
      request.response.headers.set(
        HttpHeaders.acceptRangesHeader,
        acceptRanges ?? 'bytes',
      );

      await upstreamResp.pipe(request.response);
    } catch (_) {
      try {
        request.response.statusCode = HttpStatus.badGateway;
        await request.response.close();
      } catch (_) {}
    }
  }

  Future<void> dispose() async {
    await _server?.close(force: true);
    _server = null;
    _httpClient.close(force: true);
  }
}
