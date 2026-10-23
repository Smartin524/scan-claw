/// Parsers for structured, non-URL code payloads.
///
/// Each parser returns null when the payload is not of its kind, so callers can
/// try them in order. Nothing here launches anything.
library;

/// EAN-13, EAN-8, UPC-A or UPC-E product code with a valid check digit.
bool isProductCode(String value) {
  if (!RegExp(r'^\d+$').hasMatch(value)) return false;
  if (![8, 12, 13].contains(value.length)) return false;
  final digits = value.split('').map(int.parse).toList();
  final check = digits.removeLast();
  var sum = 0;
  for (var i = 0; i < digits.length; i++) {
    // Weights 3,1,3,... counted from the digit next to the check digit.
    sum += digits[digits.length - 1 - i] * (i.isEven ? 3 : 1);
  }
  return (10 - sum % 10) % 10 == check;
}

/// Letters and digits only, with enough digits to plausibly be a parcel number.
bool looksLikeTrackingNumber(String value) =>
    RegExp(r'^[A-Za-z0-9]{8,32}$').hasMatch(value) &&
    RegExp(r'\d').allMatches(value).length >= 8;

class DetailRow {
  const DetailRow(this.label, this.value);

  final String label;
  final String value;
}

/// First leg of an IATA Bar Coded Boarding Pass (PDF417 / Aztec / QR).
class BoardingPass {
  const BoardingPass({
    required this.passenger,
    required this.bookingReference,
    required this.from,
    required this.to,
    required this.flight,
    required this.date,
    required this.seat,
  });

  final String passenger;
  final String bookingReference;
  final String from;
  final String to;
  final String flight;
  final DateTime? date;
  final String seat;

  List<DetailRow> get rows => <DetailRow>[
    DetailRow('乘客', passenger),
    DetailRow('航班', flight),
    DetailRow('航线', '$from → $to'),
    if (date case final date?) DetailRow('日期', '${date.month}月${date.day}日'),
    if (seat.isNotEmpty) DetailRow('座位', seat),
    DetailRow('订座记录', bookingReference),
  ];
}

BoardingPass? parseBoardingPass(String value, {DateTime? now}) {
  if (value.length < 60 || !RegExp(r'^M[1-9]').hasMatch(value)) return null;
  String field(int start, int end) => value.substring(start, end).trim();

  final from = field(30, 33);
  final to = field(33, 36);
  final carrier = field(36, 39);
  final number = field(39, 44).replaceFirst(RegExp(r'^0+(?=\d)'), '');
  if (!RegExp(r'^[A-Z]{3}$').hasMatch(from) ||
      !RegExp(r'^[A-Z]{3}$').hasMatch(to) ||
      carrier.isEmpty ||
      number.isEmpty) {
    return null;
  }

  // The flight date is a day of the year; pick the occurrence nearest to now.
  DateTime? date;
  final dayOfYear = int.tryParse(field(44, 47));
  if (dayOfYear != null && dayOfYear >= 1 && dayOfYear <= 366) {
    final today = now ?? DateTime.now();
    date = <DateTime>[
      for (final year in <int>[today.year - 1, today.year, today.year + 1])
        DateTime(year).add(Duration(days: dayOfYear - 1)),
    ].reduce(
      (a, b) => a.difference(today).abs() <= b.difference(today).abs() ? a : b,
    );
  }

  return BoardingPass(
    passenger: field(2, 22).replaceAll('/', ' '),
    bookingReference: field(23, 30),
    from: from,
    to: to,
    flight: '$carrier $number',
    date: date,
    seat: field(48, 52).replaceFirst(RegExp(r'^0+(?=\d)'), ''),
  );
}

/// Chinese VAT invoice QR: `01,<type>,<code>,<number>,<amount>,<yyyyMMdd>,...`.
class Invoice {
  const Invoice({
    required this.kind,
    required this.code,
    required this.number,
    required this.amount,
    required this.date,
    required this.checkCode,
  });

  final String kind;
  final String code;
  final String number;
  final String amount;
  final String date;
  final String checkCode;

  List<DetailRow> get rows => <DetailRow>[
    DetailRow('类型', kind),
    if (code.isNotEmpty) DetailRow('发票代码', code),
    DetailRow('发票号码', number),
    DetailRow('金额（不含税）', amount),
    DetailRow('开票日期', date),
    if (checkCode.isNotEmpty) DetailRow('校验码后六位', checkCode),
  ];
}

Invoice? parseInvoice(String value) {
  final parts = value.split(',');
  if (parts.length < 6 || parts[0] != '01') return null;
  final date = parts[5];
  if (!RegExp(r'^\d{8}$').hasMatch(date) || parts[3].isEmpty) return null;
  if (double.tryParse(parts[4]) == null) return null;

  const kinds = <String, String>{
    '01': '增值税专用发票',
    '04': '增值税普通发票',
    '10': '增值税电子普通发票',
    '11': '卷式普通发票',
    '14': '通行费电子普通发票',
    '20': '增值税电子专用发票',
    '31': '数电专用发票',
    '32': '数电普通发票',
  };
  final check = parts.length > 6 ? parts[6] : '';
  return Invoice(
    kind: kinds[parts[1]] ?? '发票',
    code: parts[2],
    number: parts[3],
    amount: '¥${parts[4]}',
    date:
        '${date.substring(0, 4)}年${int.parse(date.substring(4, 6))}月'
        '${int.parse(date.substring(6))}日',
    checkCode: check.length > 6 ? check.substring(check.length - 6) : check,
  );
}

/// eSIM activation code: `LPA:1$<SM-DP+ address>$<matching ID>`.
class EsimActivation {
  const EsimActivation({required this.address, required this.matchingId});

  final String address;
  final String matchingId;

  List<DetailRow> get rows => <DetailRow>[
    DetailRow('SM-DP+ 地址', address),
    if (matchingId.isNotEmpty) DetailRow('激活码', matchingId),
  ];
}

EsimActivation? parseEsim(String value) {
  if (!value.toUpperCase().startsWith('LPA:')) return null;
  final parts = value.substring(4).split(r'$');
  if (parts.length < 2 || parts[1].isEmpty) return null;
  return EsimActivation(
    address: parts[1],
    matchingId: parts.length > 2 ? parts[2] : '',
  );
}

/// Fields for Android's "insert contact" screen.
class ContactCard {
  const ContactCard({
    this.name = '',
    this.phones = const <String>[],
    this.email = '',
    this.organization = '',
    this.title = '',
    this.address = '',
    this.url = '',
    this.note = '',
  });

  final String name;
  final List<String> phones;
  final String email;
  final String organization;
  final String title;
  final String address;
  final String url;
  final String note;

  bool get isEmpty => name.isEmpty && phones.isEmpty && email.isEmpty;
}

ContactCard? parseContact(String value) {
  final upper = value.toUpperCase();
  if (upper.startsWith('BEGIN:VCARD')) return _parseVCard(value);
  if (upper.startsWith('MECARD:')) return _parseMeCard(value);
  return null;
}

ContactCard? _parseVCard(String value) {
  var name = '', email = '', organization = '', title = '', address = '';
  var url = '', note = '', structuredName = '';
  final phones = <String>[];
  for (final (key, text) in _contentLines(value)) {
    switch (key) {
      case 'FN':
        name = text;
      case 'N':
        // Family;Given;Additional;Prefix;Suffix
        final parts = text.split(';');
        structuredName = <String>[
          if (parts.length > 1) parts[1],
          parts[0],
        ].where((part) => part.isNotEmpty).join(' ');
      case 'TEL':
        if (text.isNotEmpty) phones.add(text);
      case 'EMAIL':
        if (email.isEmpty) email = text;
      case 'ORG':
        organization = text.replaceAll(';', ' ').trim();
      case 'TITLE':
        title = text;
      case 'ADR':
        address = text
            .split(';')
            .where((part) => part.trim().isNotEmpty)
            .join(', ');
      case 'URL':
        url = text;
      case 'NOTE':
        note = text;
    }
  }
  final card = ContactCard(
    name: name.isNotEmpty ? name : structuredName,
    phones: phones,
    email: email,
    organization: organization,
    title: title,
    address: address,
    url: url,
    note: note,
  );
  return card.isEmpty ? null : card;
}

ContactCard? _parseMeCard(String value) {
  final fields = _semicolonFields(value.substring('MECARD:'.length));
  final phones = <String>[];
  var name = '', email = '', address = '', url = '', note = '', org = '';
  for (final (key, text) in fields) {
    switch (key) {
      case 'N':
        // "Last,First"
        final parts = text.split(',');
        name = parts.reversed.where((part) => part.isNotEmpty).join(' ');
      case 'TEL':
        phones.add(text);
      case 'EMAIL':
        if (email.isEmpty) email = text;
      case 'ADR':
        address = text;
      case 'URL':
        url = text;
      case 'NOTE':
        note = text;
      case 'ORG':
        org = text;
    }
  }
  final card = ContactCard(
    name: name,
    phones: phones,
    email: email,
    organization: org,
    address: address,
    url: url,
    note: note,
  );
  return card.isEmpty ? null : card;
}

/// Fields for Android's "insert calendar event" screen.
class CalendarEvent {
  const CalendarEvent({
    required this.title,
    required this.start,
    this.end,
    this.allDay = false,
    this.location = '',
    this.description = '',
  });

  final String title;
  final DateTime start;
  final DateTime? end;
  final bool allDay;
  final String location;
  final String description;
}

CalendarEvent? parseEvent(String value) {
  final upper = value.toUpperCase();
  if (!upper.startsWith('BEGIN:VEVENT') &&
      !upper.startsWith('BEGIN:VCALENDAR')) {
    return null;
  }
  var title = '', location = '', description = '';
  DateTime? start, end;
  var allDay = false;
  for (final (key, text) in _contentLines(value)) {
    switch (key) {
      case 'SUMMARY':
        title = text;
      case 'LOCATION':
        location = text;
      case 'DESCRIPTION':
        description = text;
      case 'DTSTART':
        start = _parseIcsDate(text);
        allDay = RegExp(r'^\d{8}$').hasMatch(text);
      case 'DTEND':
        end = _parseIcsDate(text);
    }
  }
  if (start == null) return null;
  return CalendarEvent(
    title: title,
    start: start,
    end: end,
    allDay: allDay,
    location: location,
    description: description,
  );
}

DateTime? _parseIcsDate(String text) {
  final match = RegExp(
    r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})?(Z)?)?$',
  ).firstMatch(text.trim());
  if (match == null) return null;
  int part(int index) => int.parse(match.group(index) ?? '0');
  final args = <int>[part(1), part(2), part(3), part(4), part(5), part(6)];
  return match.group(7) == 'Z'
      ? DateTime.utc(args[0], args[1], args[2], args[3], args[4], args[5])
      : DateTime(args[0], args[1], args[2], args[3], args[4], args[5]);
}

/// Phone, SMS, e-mail and map payloads, normalised to standard URIs.
enum CommunicationKind { phone, sms, email, map }

class Communication {
  const Communication(this.kind, this.uri, {this.body = ''});

  final CommunicationKind kind;
  final Uri uri;

  /// SMS text, which Android takes as an intent extra rather than in the URI.
  final String body;
}

Communication? parseCommunication(String value) {
  final colon = value.indexOf(':');
  if (colon <= 0) return null;
  final scheme = value.substring(0, colon).toLowerCase();
  final rest = value.substring(colon + 1);
  switch (scheme) {
    case 'tel':
      final number = rest.trim();
      if (number.isEmpty) return null;
      return Communication(
        CommunicationKind.phone,
        Uri(scheme: 'tel', path: number),
      );
    case 'smsto':
    case 'sms':
      // "SMSTO:<number>:<message>" or "sms:<number>?body=<message>".
      final query = rest.indexOf('?');
      final numberPart = query >= 0 ? rest.substring(0, query) : rest;
      final split = numberPart.indexOf(':');
      final number =
          (split >= 0 ? numberPart.substring(0, split) : numberPart).trim();
      final body =
          split >= 0
              ? numberPart.substring(split + 1)
              : query >= 0
              ? Uri.splitQueryString(rest.substring(query + 1))['body'] ?? ''
              : '';
      if (number.isEmpty) return null;
      return Communication(
        CommunicationKind.sms,
        Uri(scheme: 'smsto', path: number),
        body: body,
      );
    case 'mailto':
      final uri = Uri.tryParse(value);
      return uri == null ? null : Communication(CommunicationKind.email, uri);
    case 'matmsg':
      // "MATMSG:TO:<address>;SUB:<subject>;BODY:<body>;;"
      final fields = {for (final (k, v) in _semicolonFields(rest)) k: v};
      final to = fields['TO'] ?? '';
      if (to.isEmpty) return null;
      return Communication(
        CommunicationKind.email,
        Uri(
          scheme: 'mailto',
          path: to,
          query: _encodeQuery(<String, String>{
            if ((fields['SUB'] ?? '').isNotEmpty) 'subject': fields['SUB']!,
            if ((fields['BODY'] ?? '').isNotEmpty) 'body': fields['BODY']!,
          }),
        ),
      );
    case 'geo':
      if (!RegExp(r'^-?\d').hasMatch(rest)) return null;
      return Communication(CommunicationKind.map, Uri.parse('geo:$rest'));
  }
  return null;
}

String? _encodeQuery(Map<String, String> parameters) {
  if (parameters.isEmpty) return null;
  // mailto expects %20 for spaces, not '+'.
  return parameters.entries
      .map((e) => '${e.key}=${Uri.encodeComponent(e.value)}')
      .join('&');
}

/// vCard / iCalendar content lines as (upper-case name, unescaped value).
Iterable<(String, String)> _contentLines(String value) sync* {
  final unfolded = value
      .replaceAll('\r\n', '\n')
      .replaceAll(RegExp(r'\n[ \t]'), '');
  for (final line in unfolded.split('\n')) {
    final colon = line.indexOf(':');
    if (colon <= 0) continue;
    // Drop parameters such as "TEL;TYPE=CELL" and group prefixes ("item1.").
    final name = line.substring(0, colon).split(';').first.split('.').last;
    yield (name.toUpperCase(), _unescape(line.substring(colon + 1).trim()));
  }
}

/// MECARD/MATMSG `KEY:value;` fields, honouring backslash escapes.
List<(String, String)> _semicolonFields(String value) {
  final fields = <(String, String)>[];
  final buffer = StringBuffer();
  var escaped = false;
  void flush() {
    final field = buffer.toString();
    buffer.clear();
    final colon = field.indexOf(':');
    if (colon > 0) {
      fields.add((
        field.substring(0, colon).toUpperCase(),
        field.substring(colon + 1),
      ));
    }
  }

  for (final char in value.split('')) {
    if (escaped) {
      buffer.write(char);
      escaped = false;
    } else if (char == r'\') {
      escaped = true;
    } else if (char == ';') {
      flush();
    } else {
      buffer.write(char);
    }
  }
  flush();
  return fields;
}

String _unescape(String text) => text
    .replaceAll(r'\n', '\n')
    .replaceAll(r'\N', '\n')
    .replaceAll(r'\,', ',')
    .replaceAll(r'\;', ';')
    .replaceAll(r'\\', r'\');
