import 'package:flutter_test/flutter_test.dart';
import 'package:xiaowo/features/mcp/mcp_store.dart';

void main() {
  group('MCP JSON-RPC response decoding', () {
    test('decodes a normal JSON response', () {
      final response = McpStore.decodeRpcResponse(
        '{"jsonrpc":"2.0","id":1,"result":{"tools":[]}}',
      );
      expect((response['result'] as Map)['tools'], isEmpty);
    });

    test('decodes a Streamable HTTP SSE response', () {
      final response = McpStore.decodeRpcResponse(
        'event: message\ndata: {"jsonrpc":"2.0","id":2,"result":{"content":[]}}\n\n',
      );
      expect(response['id'], 2);
      expect(response['result'], isA<Map>());
    });

    test('skips SSE progress notifications and returns the actual response', () {
      final response = McpStore.decodeRpcResponse(
        'event: message\\ndata: {"jsonrpc":"2.0","method":"notifications/progress","params":{"progress":1}}\\n\\n'
        'event: message\\ndata: {"jsonrpc":"2.0","id":4,"result":{"tools":[{"name":"one"}]}}\\n\\n',
      );
      expect(response['id'], 4);
      expect((response['result'] as Map)['tools'], hasLength(1));
    });

    test('joins multiline SSE data fields into one JSON payload', () {
      final response = McpStore.decodeRpcResponse(
        'event: message\\ndata: {"jsonrpc":"2.0",\\ndata: "id":5,"result":{"ok":true}}\\n\\n',
      );
      expect(response['id'], 5);
      expect((response['result'] as Map)['ok'], isTrue);
    });

    test('ignores malformed SSE events before a valid response', () {
      final response = McpStore.decodeRpcResponse(
        'event: message\\ndata: not-json\\n\\n'
        'event: message\\ndata: {"jsonrpc":"2.0","id":6,"result":{}}\\n\\n',
      );
      expect(response['id'], 6);
    });

    test('surfaces JSON-RPC errors from SSE', () {
      expect(
        () => McpStore.decodeRpcResponse(
          'event: message\ndata: {"jsonrpc":"2.0","id":3,"error":{"code":-32601,"message":"Method not found"}}\n\n',
        ),
        throwsA(isA<Exception>().having((error) => error.toString(), 'message', contains('Method not found'))),
      );
    });

    test('rejects malformed or empty SSE payloads', () {
      expect(
        () => McpStore.decodeRpcResponse('event: message\ndata: [DONE]\n\n'),
        throwsFormatException,
      );
    });
  });
}
