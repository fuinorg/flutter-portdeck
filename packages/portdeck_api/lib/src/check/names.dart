/// The forms of names that hold for all files and messages.
library;

/// A domain written backwards and a name, such as `org.example.machines`.
final RegExp domainName = RegExp(r'^[a-z][a-z0-9-]*(\.[a-z0-9][a-z0-9_-]*){2,}$');

const String domainNameInWords = 'a domain written backwards and a name, in lower case, such as "org.example.machines"';

/// The first part of an address, such as `order`.
final RegExp kindName = RegExp(r'^[a-z][a-z0-9-]*$');

const String kindNameInWords = 'a word in lower case, such as "order"';
