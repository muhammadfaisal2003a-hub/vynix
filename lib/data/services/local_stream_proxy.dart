import 'dart:async';
import 'dart:io';

class _ProxiedTarget {
  final String url;
  final Map<String, String> headers;

  const _ProxiedTarget({required this.url, required this.headers});
}

/// Local HTTP proxy on 127.0.0.1 bridging YouTube/Innertube streams to ExoPlayer
/// with exact User-Agent headers and full byte-range seeking support.
class LocalStreamProxy {
  HttpServer? _server;
  final HttpClient _httpClient = HttpClient()
    ..autoUncompress = false
    ..connectionTimeout = const Duration(seconds: 15);

  final Map<String, _ProxiedTarget> _targets = {};
  int _counter = 0;

  Future<void> start() async {
    if (_server != null) return;
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen(_handleRequest);
  }

  Future<String> registerStream(
    String url, {
    Map<String, String>? headers,
  }) async {
    await start();
    final token = (++_counter).toString();
    _targets[token] = _ProxiedTarget(
      url: url,
      headers: headers ?? const {},
    );
    if (_targets.length > 20) {
      final oldestKey = _targets.keys.first;
      if (oldestKey != token) {
        _targets.remove(oldestKey);
      }
    }
    return 'http://127.0.0.1:${_server!.port}/stream?id=$token';
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final token = request.uri.queryParameters['id'];
    final target = token != null ? _targets[token] : null;
    if (target == null) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }

    try {
      final upstreamUri = Uri.parse(target.url);
      final upstreamReq = request.method.toUpperCase() == 'HEAD'
          ? await _httpClient.headUrl(upstreamUri)
          : await _httpClient.getUrl(upstreamUri);

      target.headers.forEach((k, v) {
        upstreamReq.headers.set(k, v);
      });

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

      final contentLength = upstreamResp.headers.value(HttpHeaders.contentLengthHeader);
      if (contentLength != null) {
        request.response.headers.set(HttpHeaders.contentLengthHeader, contentLength);
      }

      final contentRange = upstreamResp.headers.value(HttpHeaders.contentRangeHeader);
      if (contentRange != null) {
        request.response.headers.set(HttpHeaders.contentRangeHeader, contentRange);
      }

      final acceptRanges = upstreamResp.headers.value(HttpHeaders.acceptRangesHeader);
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
