import 'package:http/http.dart' as http;

class NetworkDiscovery {
  static Future<bool> testBackend(
    String host, {
    int port = 8000,
    Duration timeout = const Duration(milliseconds: 700),
  }) async {
    try {
      final uri = Uri.parse('http://$host:$port/');
      final res = await http.get(uri).timeout(timeout);
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<List<String>> getLocalIpv4Addresses() async {
    return ['127.0.0.1'];
  }

  static Future<String?> discoverServerIp({
    int port = 8000,
    Function(String status)? onProgress,
  }) async {
    return '127.0.0.1';
  }
}
