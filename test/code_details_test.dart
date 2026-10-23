import 'package:flutter_test/flutter_test.dart';
import 'package:saomaxia/src/scanner/code_details.dart';

void main() {
  test('accepts product codes only with a valid check digit', () {
    for (final code in <String>['4006381333931', '036000291452', '73513537']) {
      expect(isProductCode(code), isTrue, reason: code);
    }
    expect(isProductCode('4006381333932'), isFalse);
    expect(isProductCode('12345'), isFalse);
  });

  test('recognises parcel-number-like codes', () {
    expect(looksLikeTrackingNumber('SF1234567890123'), isTrue);
    expect(looksLikeTrackingNumber('hello world'), isFalse);
    expect(looksLikeTrackingNumber('ABCDEFGH12'), isFalse);
  });

  test('parses the first leg of an IATA boarding pass', () {
    const value =
        'M1DESMARAIS/LUC       EABC123 YULFRAAC 0834 326J001A0025 100';
    final pass = parseBoardingPass(value, now: DateTime(2026, 10, 1))!;
    expect(pass.passenger, 'DESMARAIS LUC');
    expect(pass.bookingReference, 'ABC123');
    expect(pass.from, 'YUL');
    expect(pass.to, 'FRA');
    expect(pass.flight, 'AC 834');
    expect(pass.seat, '1A');
    expect(pass.date, DateTime(2026, 11, 22));
    expect(parseBoardingPass('M1 too short'), isNull);
  });

  test('parses Chinese invoice codes', () {
    final invoice =
        parseInvoice(
          '01,10,033001900111,12345678,100.00,20231201,12345678901234567890,ABCD',
        )!;
    expect(invoice.kind, '增值税电子普通发票');
    expect(invoice.number, '12345678');
    expect(invoice.amount, '¥100.00');
    expect(invoice.date, '2023年12月1日');
    expect(invoice.checkCode, '567890');
    expect(parseInvoice('01,hello'), isNull);
  });

  test('parses eSIM activation codes', () {
    final esim = parseEsim(r'LPA:1$smdp.example.com$ABC-123')!;
    expect(esim.address, 'smdp.example.com');
    expect(esim.matchingId, 'ABC-123');
    expect(parseEsim('LPA:'), isNull);
  });

  test('parses vCard and MECARD contacts', () {
    final vcard =
        parseContact(
          'BEGIN:VCARD\nVERSION:3.0\nN:Doe;John\nFN:John Doe\n'
          'TEL;TYPE=CELL:+60123456789\nTEL:+6567890123\nEMAIL:john@example.com\n'
          'ORG:Example Ltd\nTITLE:CEO\nADR:;;1 Main St;Kuala Lumpur;;50000;MY\n'
          'END:VCARD',
        )!;
    expect(vcard.name, 'John Doe');
    expect(vcard.phones, <String>['+60123456789', '+6567890123']);
    expect(vcard.email, 'john@example.com');
    expect(vcard.organization, 'Example Ltd');
    expect(vcard.address, '1 Main St, Kuala Lumpur, 50000, MY');

    final mecard =
        parseContact(r'MECARD:N:Tan,Wei;TEL:91234567;EMAIL:a\;b@x.sg;;')!;
    expect(mecard.name, 'Wei Tan');
    expect(mecard.phones, <String>['91234567']);
    expect(mecard.email, 'a;b@x.sg');
  });

  test('parses calendar events', () {
    final event =
        parseEvent(
          'BEGIN:VEVENT\nSUMMARY:Team dinner\nLOCATION:Marina Bay\n'
          'DTSTART:20261101T110000Z\nDTEND:20261101T130000Z\nEND:VEVENT',
        )!;
    expect(event.title, 'Team dinner');
    expect(event.start, DateTime.utc(2026, 11, 1, 11));
    expect(event.end, DateTime.utc(2026, 11, 1, 13));
    expect(event.allDay, isFalse);

    final allDay = parseEvent('BEGIN:VEVENT\nDTSTART:20261225\nEND:VEVENT')!;
    expect(allDay.allDay, isTrue);
    expect(allDay.start, DateTime(2026, 12, 25));
  });

  test('normalises phone, SMS, e-mail and map payloads', () {
    expect(
      parseCommunication('TEL:+6512345678')!.uri.toString(),
      'tel:+6512345678',
    );

    final sms = parseCommunication('SMSTO:+6512345678:Hello there')!;
    expect(sms.kind, CommunicationKind.sms);
    expect(sms.uri.toString(), 'smsto:+6512345678');
    expect(sms.body, 'Hello there');

    final mail =
        parseCommunication(
          'MATMSG:TO:hi@example.com;SUB:Hello world;BODY:Body;;',
        )!;
    expect(mail.kind, CommunicationKind.email);
    expect(
      mail.uri.toString(),
      'mailto:hi@example.com?subject=Hello%20world&body=Body',
    );

    expect(
      parseCommunication('geo:1.2834,103.8607')!.kind,
      CommunicationKind.map,
    );
    expect(parseCommunication('geo:abc'), isNull);
    expect(parseCommunication('https://example.com'), isNull);
  });
}
