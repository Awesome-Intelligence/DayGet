import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:kit_agent/kit_agent.dart' show ModelProvider;

/// 连接测试结果分类（UI 按此给本地化提示，不吞错误、不假成功）。
enum AiConnectionOutcome {
  success,
  authFailed,
  network,
  timeout,
  serverError,
  invalidConfig,
}

/// 连接测试结果。
class AiConnectionResult {
  const AiConnectionResult(this.outcome, {this.statusCode});

  final AiConnectionOutcome outcome;

  /// 服务端返回的 HTTP 状态码（仅 serverError 时有值）。
  final int? statusCode;

  bool get ok => outcome == AiConnectionOutcome.success;

  @override
  String toString() =>
      'AiConnectionResult(${outcome.name}${statusCode == null ? '' : ', $statusCode'})';
}

/// 连接测试输入（绝不写日志 / 不落盘）。
class AiConnectionRequest {
  const AiConnectionRequest({
    required this.provider,
    required this.apiKey,
    required this.model,
    this.baseUrl = '',
  });

  final ModelProvider provider;
  final String baseUrl;
  final String apiKey;
  final String model;
}

/// 连接测试能力：底座 kit-agent 暂无 ping / 连接测试公开接口（已登记底座诉求），
/// app 层按 [ModelProvider] 发一条最小请求验证已保存配置。
abstract class AiConnectionTester {
  Future<AiConnectionResult> test(AiConnectionRequest request);
}

/// 真实实现：直连服务商官方端点发一条 `max_tokens: 1` 的最小 POST。
///
/// 结果只按 HTTP 状态码 / 网络异常分类，不打印请求头与响应正文（key 不进日志）。
class HttpAiConnectionTester implements AiConnectionTester {
  const HttpAiConnectionTester({this.timeout = const Duration(seconds: 15)});

  final Duration timeout;

  @override
  Future<AiConnectionResult> test(AiConnectionRequest request) async {
    final key = request.apiKey.trim();
    final model = request.model.trim();
    if (key.isEmpty || model.isEmpty) {
      return const AiConnectionResult(AiConnectionOutcome.invalidConfig);
    }
    final endpoint = _endpointFor(request.provider, model, key, request.baseUrl);
    if (endpoint == null) {
      return const AiConnectionResult(AiConnectionOutcome.invalidConfig);
    }
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      return await _send(client, endpoint).timeout(timeout);
    } on TimeoutException {
      return const AiConnectionResult(AiConnectionOutcome.timeout);
    } on SocketException {
      return const AiConnectionResult(AiConnectionOutcome.network);
    } on HandshakeException {
      return const AiConnectionResult(AiConnectionOutcome.network);
    } on HttpException {
      return const AiConnectionResult(AiConnectionOutcome.network);
    } catch (_) {
      return const AiConnectionResult(AiConnectionOutcome.network);
    } finally {
      client.close(force: true);
    }
  }

  Future<AiConnectionResult> _send(
    HttpClient client,
    _Endpoint endpoint,
  ) async {
    final request = await client.postUrl(endpoint.uri);
    request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
    endpoint.headers.forEach(request.headers.set);
    request.add(utf8.encode(jsonEncode(endpoint.body)));
    final response = await request.close();
    final status = response.statusCode;
    await response.drain<void>();
    if (status >= 200 && status < 300) {
      return const AiConnectionResult(AiConnectionOutcome.success);
    }
    if (status == 401 || status == 403) {
      return const AiConnectionResult(AiConnectionOutcome.authFailed);
    }
    return AiConnectionResult(
      AiConnectionOutcome.serverError,
      statusCode: status,
    );
  }

  _Endpoint? _endpointFor(ModelProvider provider, String model, String key, String baseUrl) {
    switch (provider) {
      case ModelProvider.anthropic:
        return _Endpoint(
          uri: Uri.parse('${ModelProvider.anthropic.defaultBaseUrl}/v1/messages'),
          headers: {
            'x-api-key': key,
            'anthropic-version': '2023-06-01',
          },
          body: {
            'model': model,
            'max_tokens': 1,
            'messages': [
              {'role': 'user', 'content': 'ping'},
            ],
          },
        );
      case ModelProvider.openAi:
        return _Endpoint(
          uri: Uri.parse(
            '${ModelProvider.openAi.defaultBaseUrl}/v1/chat/completions',
          ),
          headers: {'authorization': 'Bearer $key'},
          body: {
            'model': model,
            'max_tokens': 1,
            'messages': [
              {'role': 'user', 'content': 'ping'},
            ],
          },
        );
      case ModelProvider.gemini:
        return _Endpoint(
          uri: Uri.parse(
            '${ModelProvider.gemini.defaultBaseUrl}/v1beta/models/$model:generateContent',
          ),
          headers: {'x-goog-api-key': key},
          body: {
            'contents': [
              {
                'parts': [
                  {'text': 'ping'},
                ],
              },
            ],
            'generationConfig': {'maxOutputTokens': 1},
          },
        );
      case ModelProvider.openAiCompatible:
        final root = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
        if (root.isEmpty) return null;
        return _Endpoint(
          uri: Uri.parse('$root/chat/completions'),
          headers: {'authorization': 'Bearer $key'},
          body: {
            'model': model,
            'max_tokens': 1,
            'messages': [
              {'role': 'user', 'content': 'ping'},
            ],
          },
        );
      case ModelProvider.bedrock:
      case ModelProvider.openAiResponses:
        return null;
    }
  }
}

class _Endpoint {
  const _Endpoint({required this.uri, required this.headers, required this.body});

  final Uri uri;
  final Map<String, String> headers;
  final Map<String, Object?> body;
}
