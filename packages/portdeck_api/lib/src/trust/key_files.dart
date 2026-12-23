/// Keys in files, for the commands.
library;

import 'dart:io';

import 'signature.dart';

/// The private key in [file], or what is wrong in words.
({List<int>? key, String? fault}) readPrivateKey(File file) {
  if (!file.existsSync()) return (key: null, fault: 'there is no file "${file.path}"');
  if (repositoryOf(file) case final repository?) {
    return (key: null, fault: '"${file.path}" lies in the Git repository ${repository.path}. $_keepOut');
  }
  final key = readKey(file.readAsStringSync());
  return (key: key, fault: key == null ? '"${file.path}" does not hold a private key' : null);
}

const _keepOut = 'Whoever has a private key can sign in your name, so it must not get into one; keep it elsewhere.';

/// Why a private key must not be written to [file]; null if it may.
String? whyNotHere(File file) {
  if (file.existsSync()) return '"${file.path}" is there already, and a key that is lost cannot be made again';
  final repository = repositoryOf(file);
  return repository == null ? null : '"${file.path}" would lie in the Git repository ${repository.path}. $_keepOut';
}

/// The Git repository a file lies in, or would.
Directory? repositoryOf(File file) {
  var at = file.absolute.parent;
  // By its real path, since a link may lead into one.
  if (at.existsSync()) at = Directory(at.resolveSymbolicLinksSync());
  while (true) {
    if (FileSystemEntity.typeSync('${at.path}/.git') != FileSystemEntityType.notFound) return at;
    if (at.parent.path == at.path) return null;
    at = at.parent;
  }
}
