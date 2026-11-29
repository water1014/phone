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
