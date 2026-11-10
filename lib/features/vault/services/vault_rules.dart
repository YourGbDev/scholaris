// lib/features/vault/services/vault_rules.dart
//
// Client mirror of the Vault rules in migration 0044. The server enforces
// all of them again; these give the student a clear message before upload.


import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Server cap per file (bucket file_size_limit and table check in 0044).
const int kVaultMaxBytes = 5 * 1024 * 1024;

/// Longest photo edge after compression. Large enough to read a document.
const int kVaultPhotoMaxEdge = 2000;

/// Photos at or under this size and edge are kept as they are.
const int kVaultPhotoKeepBytes = 1024 * 1024;

/// A problem the student can act on. [message] is shown as-is.
class VaultException implements Exception {
  const VaultException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The allowed file types: extension in the stored path -> mime type.
const Map<String, String> kVaultMimeByExtension = {
  'pdf': 'application/pdf',
  'jpg': 'image/jpeg',
  'png': 'image/png',
  'heic': 'image/heic',
};

/// Mime type for a picked file name, or null when the type is not allowed.
String? vaultMimeForFileName(String fileName) {
  final dot = fileName.lastIndexOf('.');
  if (dot < 0) return null;
  var ext = fileName.substring(dot + 1).toLowerCase();
  if (ext == 'jpeg') ext = 'jpg';
  return kVaultMimeByExtension[ext];
}

String vaultExtensionForMime(String mime) => kVaultMimeByExtension.entries
    .firstWhere(
      (e) => e.value == mime,
      orElse: () => throw VaultException('This file type is not supported.'),
    )
    .key;

/// Same test as migration 0042/0044: a known birth date less than 18 years
/// before [today]. An unknown birth date is not treated as a minor.
bool isUnder18(DateTime? birthDate, DateTime today) {
  if (birthDate == null) return false;
  final day = DateTime(today.year, today.month, today.day);
  final eighteenYearsAgo = DateTime(day.year - 18, day.month, day.day);
  final born = DateTime(birthDate.year, birthDate.month, birthDate.day);
  return born.isAfter(eighteenYearsAgo);
}

/// Whether saving an income proof is blocked: under 18 with no recorded
/// guardian consent.
bool incomeProofNeedsGuardianConsent({
  required DateTime? birthDate,
  required DateTime? guardianConsentAt,
  required DateTime today,
}) =>
    guardianConsentAt == null && isUnder18(birthDate, today);

const String kIncomeProofConsentMessage =
    'Students under 18 need a guardian\'s consent before saving proof of '
    'income. Add your guardian\'s details in your profile first.';

/// A file ready to upload: allowed type, compressed when it is a large photo.
class PreparedVaultFile {
  const PreparedVaultFile({required this.bytes, required this.mime});
  final Uint8List bytes;
  final String mime;
  String get extension => vaultExtensionForMime(mime);
}

/// Checks the type, compresses large JPEG/PNG photos, then checks the size.
/// PDFs and HEIC photos are uploaded unchanged.
Future<PreparedVaultFile> prepareVaultFile({
  required Uint8List bytes,
  required String fileName,
}) async {
  final mime = vaultMimeForFileName(fileName);
  if (mime == null) {
    throw const VaultException(
      'Choose a PDF, JPG, PNG or HEIC file.',
    );
  }
  if (bytes.isEmpty) {
    throw const VaultException('This file is empty.');
  }
  var prepared = PreparedVaultFile(bytes: bytes, mime: mime);
  if (mime == 'image/jpeg' || mime == 'image/png') {
    final compressed = await compute(compressVaultPhoto, bytes);
    if (compressed != null) {
      prepared = PreparedVaultFile(bytes: compressed, mime: 'image/jpeg');
    }
  }
  if (prepared.bytes.length > kVaultMaxBytes) {
    throw VaultException(
      mime == 'application/pdf'
          ? 'This PDF is larger than 5 MB. Try a smaller scan.'
          : 'This photo is larger than 5 MB even after compression.',
    );
  }
  return prepared;
}

/// Shrinks a JPEG or PNG photo to [kVaultPhotoMaxEdge] and re-encodes it as
/// JPEG. Returns null when the original is already small enough or the
/// result would not be smaller. Throws [VaultException] when the image
/// cannot be read. Top-level so it can run in an isolate.
Uint8List? compressVaultPhoto(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const VaultException('We couldn\'t read this photo. Try another file.');
  }
  final longest =
      decoded.width > decoded.height ? decoded.width : decoded.height;
  if (longest <= kVaultPhotoMaxEdge && bytes.length <= kVaultPhotoKeepBytes) {
    return null;
  }
  var image = decoded;
  if (longest > kVaultPhotoMaxEdge) {
    image = decoded.width >= decoded.height
        ? img.copyResize(decoded, width: kVaultPhotoMaxEdge)
        : img.copyResize(decoded, height: kVaultPhotoMaxEdge);
  }
  if (image.hasAlpha) {
    // JPEG has no transparency: put the page on white, not black.
    final background = img.Image(width: image.width, height: image.height)
      ..clear(img.ColorRgb8(255, 255, 255));
    image = img.compositeImage(background, image);
  }
  final out = img.encodeJpg(image, quality: 80);
  return out.length < bytes.length ? out : null;
}
