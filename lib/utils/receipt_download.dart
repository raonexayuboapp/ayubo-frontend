import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../services/api_service.dart';
import '../services/snackbar_service.dart';

/// Downloads an order's receipt and opens it in the device's PDF viewer (which can save or share it).
/// It shows its own messages, so a screen only has to call it.
Future<void> downloadReceipt(
  BuildContext context,
  int orderId,
  String orderNumber, {
  bool admin = false,
}) async {
  SnackbarService.show(
    const SnackBar(content: Text('Preparing your receipt…')),
    context: context,
  );

  final (bytes, error) = await ApiService.instance.downloadReceipt(
    orderId,
    admin: admin,
  );
  SnackbarService.dismissAll(context: context);

  if (bytes == null) {
    SnackbarService.showMessage(
      error ?? 'The receipt could not be downloaded.',
      context: context.mounted ? context : null,
    );
    return;
  }

  try {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/Receipt-$orderNumber.pdf');
    await file.writeAsBytes(bytes, flush: true);

    final result = await OpenFilex.open(file.path, type: 'application/pdf');
    if (result.type != ResultType.done) {
      SnackbarService.showMessage(
        'The receipt was saved, but no app on this phone can open PDF files.',
        context: context.mounted ? context : null,
      );
    }
  } catch (_) {
    SnackbarService.showMessage(
      'The receipt could not be saved on this device.',
      context: context.mounted ? context : null,
    );
  }
}
