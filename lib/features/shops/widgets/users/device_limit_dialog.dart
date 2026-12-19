import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:zonixweb/features/shops/models/user_device_limit.dart';

class DeviceLimitDialog extends StatefulWidget {
  const DeviceLimitDialog({super.key, required this.current});

  final int current;

  @override
  State<DeviceLimitDialog> createState() => _DeviceLimitDialogState();
}

class _DeviceLimitDialogState extends State<DeviceLimitDialog> {
  late final _controller = TextEditingController(
    text: '${widget.current < 1 ? 1 : widget.current}',
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String? _validate() => UserDeviceLimit.limitError(_controller.text);

  void _save() {
    final error = _validate();
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(int.parse(_controller.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Device limit'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'How many devices this user can be signed in on at once. '
            'Signing in on one more device asks first, then signs out the '
            'oldest device.',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: 'Devices',
              helperText: '1 or more',
              errorText: _error,
              errorMaxLines: 3,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = _validate());
            },
            onSubmitted: (_) => _save(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
