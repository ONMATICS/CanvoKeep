import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../conversation/domain/chat_message.dart';
import '../domain/vcard_parser.dart';
import 'file_attachment_tile.dart';

Future<void> showContactSheet(
  BuildContext context, {
  required File file,
  required ChatAttachment attachment,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
    builder: (_) => ContactSheet(file: file, attachment: attachment),
  );
}

class ContactSheet extends ConsumerStatefulWidget {
  const ContactSheet({super.key, required this.file, required this.attachment});

  final File file;
  final ChatAttachment attachment;

  @override
  ConsumerState<ContactSheet> createState() => _ContactSheetState();
}

class _ContactSheetState extends ConsumerState<ContactSheet> {
  late final Future<List<VCardContact>> _contacts = readVCardFile(widget.file);

  Future<void> _copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Copied'), duration: Duration(seconds: 1)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      child: FutureBuilder<List<VCardContact>>(
        future: _contacts,
        builder: (context, snapshot) {
          final contacts = snapshot.data;
          final loading = snapshot.connectionState != ConnectionState.done;

          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            children: [
              if (loading)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (contacts == null || contacts.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'Contact details can’t be shown for this file.',
                    style: theme.textTheme.bodyLarge,
                  ),
                )
              else
                for (final contact in contacts) ...[
                  Text(contact.name, style: theme.textTheme.titleLarge),
                  if (contact.organization != null || contact.title != null)
                    Text(
                      [contact.title, contact.organization].whereType<String>().join(' · '),
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  for (final phone in contact.phones)
                    _ValueTile(icon: Icons.phone_outlined, entry: phone, onCopy: _copy),
                  for (final email in contact.emails)
                    _ValueTile(icon: Icons.mail_outline, entry: email, onCopy: _copy),
                  const SizedBox(height: 16),
                ],
              OutlinedButton.icon(
                onPressed: () => openAttachmentExternally(context, ref, widget.attachment),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text('Open in another app'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ValueTile extends StatelessWidget {
  const _ValueTile({required this.icon, required this.entry, required this.onCopy});

  final IconData icon;
  final VCardEntry entry;
  final ValueChanged<String> onCopy;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Icon(icon),
      title: Text(entry.value),
      subtitle: Text(entry.label),
      trailing: const Icon(Icons.copy, size: 18),
      onTap: () => onCopy(entry.value),
    );
  }
}
