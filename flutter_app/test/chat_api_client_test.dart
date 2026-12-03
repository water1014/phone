import 'package:flutter_test/flutter_test.dart';
import 'package:xiaowo/features/chat/chat_api_client.dart';

void main() {
  test('tool plans preserve provider length-limit finish reason', () {
    const plan = ChatToolPlan(finishReason: 'length');
    expect(plan.finishReason, 'length');
  });

  test('tool stream activity can be reported without visible text', () {
    const event = ChatStreamEvent(toolPlanActivity: true);
    expect(event.toolPlanActivity, isTrue);
    expect(event.textDelta, isEmpty);
  });

  test('API key field counts as authentication', () {
    const config = ChatApiConfig(apiKey: 'sk-test');
    expect(ChatApiClient.hasAuthentication(config), isTrue);
  });

  test('Authorization custom header can authenticate without API key field', () {
    const config = ChatApiConfig(
      customHeaders: '{"Authorization":"Bearer custom-token"}',
    );
    expect(ChatApiClient.hasAuthentication(config), isTrue);
  });

  test('API key custom header is case insensitive', () {
    const config = ChatApiConfig(
      customHeaders: '{"X-API-KEY":"custom-token"}',
    );
    expect(ChatApiClient.hasAuthentication(config), isTrue);
  });

  test('empty or unrelated custom headers are not authentication', () {
    const empty = ChatApiConfig(customHeaders: '{"X-Trace-Id":"123"}');
    const blank = ChatApiConfig(customHeaders: '');
    expect(ChatApiClient.hasAuthentication(empty), isFalse);
    expect(ChatApiClient.hasAuthentication(blank), isFalse);
  });

  test('malformed custom header JSON is not authentication', () {
    const config = ChatApiConfig(customHeaders: 'not-json');
    expect(ChatApiClient.hasAuthentication(config), isFalse);
  });

  test('Cookie header can supply custom authentication', () {
    const config = ChatApiConfig(customHeaders: '{"Cookie":"session=custom-token"}');
    expect(ChatApiClient.hasAuthentication(config), isTrue);
  });
}
