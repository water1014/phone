import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xiaowo/features/chat/chat_preferences.dart';
import 'package:xiaowo/features/contacts/contact_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ChatPreferenceStore.load();
  });

  test('editing the active contact updates the chat identity', () async {
    await ContactStore.saveAll([
      const ContactRecord(id: 'songqi', name: '宋祁', avatarPath: '/old/avatar.png'),
    ]);
    await ContactStore.setActive('songqi');
    await ContactStore.upsert(
      const ContactRecord(id: 'songqi', name: '祁先生', avatarPath: '/new/avatar.png'),
    );
    expect(ChatPreferenceStore.value.value.partnerName, '祁先生');
    expect(ChatPreferenceStore.value.value.partnerAvatarPath, '/new/avatar.png');
  });

  test('deleting the last active contact clears stale chat identity', () async {
    await ContactStore.saveAll([
      const ContactRecord(id: 'songqi', name: '祁先生', avatarPath: '/old/avatar.png'),
    ]);
    await ContactStore.setActive('songqi');

    await ContactStore.delete('songqi');

    expect(ChatPreferenceStore.value.value.partnerName, '宋祁');
    expect(ChatPreferenceStore.value.value.partnerAvatarPath, '');
  });
}
