// GST tax invoice / estimate as a PDF (A4), with a UPI QR for unpaid bills.
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'main.dart';
import 'store.dart';

final _money = NumberFormat.currency(locale: 'en_IN', symbol: '', decimalDigits: 2);

String amountInWords(num n) {
  const ones = ['', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten', 'Eleven', 'Twelve',
    'Thirteen', 'Fourteen', 'Fifteen', 'Sixteen', 'Seventeen', 'Eighteen', 'Nineteen'];
  const tens = ['', '', 'Twenty', 'Thirty', 'Forty', 'Fifty', 'Sixty', 'Seventy', 'Eighty', 'Ninety'];
  String two(int x) => x < 20 ? ones[x] : tens[x ~/ 10] + (x % 10 > 0 ? ' ${ones[x % 10]}' : '');
  String three(int x) => x >= 100 ? '${ones[x ~/ 100]} Hundred${x % 100 > 0 ? ' ${two(x % 100)}' : ''}' : two(x);
  var v = n.round();
  if (v == 0) return 'Zero';
  final parts = <String>[];
  final crore = v ~/ 10000000; v %= 10000000;
  final lakh = v ~/ 100000; v %= 100000;
  final thousand = v ~/ 1000; v %= 1000;
  if (crore > 0) parts.add('${amountInWords(crore)} Crore');
  if (lakh > 0) parts.add('${two(lakh)} Lakh');
  if (thousand > 0) parts.add('${two(thousand)} Thousand');
  if (v > 0) parts.add(three(v));
  return parts.join(' ');
}

Future<Uint8List> buildBillPdf(Map<String, dynamic> b) async {
  // Noto Sans has the ₹ sign and works for names typed in English; falls back to Helvetica offline.
  pw.ThemeData theme;
  try {
    theme = pw.ThemeData.withFont(base: await PdfGoogleFonts.notoSansRegular(), bold: await PdfGoogleFonts.notoSansBold());
  } catch (_) {
    theme = pw.ThemeData.base();
  }
  String rs(num v) => 'Rs. ${_money.format(v)}';
  final isInvoice = b['kind'] == 'invoice';
  final gstOn = b['gstOn'] == true;
  final inter = b['inter'] == true;
  final title = !isInvoice ? 'ESTIMATE' : gstOn ? 'TAX INVOICE' : 'BILL OF SUPPLY';
  final pg = '${b['partyGstin'] ?? ''}';
  final pos = pg.length >= 2 ? pg.substring(0, 2) : (store.gstin.length >= 2 ? store.gstin.substring(0, 2) : '');
  final unpaid = isInvoice && b['mode'] == 'credit' && b['status'] != 'cancelled';
  final upi = unpaid ? store.upiLink(numOf(b['total']), '${b['no']}') : '';
  final lines = (b['lines'] as List).cast<Map>();
  final date = DateFormat('d MMM yyyy').format(DateTime.fromMillisecondsSinceEpoch(b['t'] as int));
  const green = PdfColor.fromInt(0xFF0F5132);

  final doc = pw.Document(theme: theme, title: '${b['no']}');
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(32),
    build: (ctx) => [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(store.shopName, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: green)),
          if (store.owner.isNotEmpty || store.shopPhone.isNotEmpty) pw.Text([store.owner, store.shopPhone].where((x) => x.isNotEmpty).join(' · ')),
          if (store.gstin.isNotEmpty) pw.Text('GSTIN: ${store.gstin}${store.state.isNotEmpty ? ' · ${store.state}' : ''}'),
        ]),
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Text(title, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, letterSpacing: 1)),
          pw.Text('No: ${b['no']}'),
          pw.Text('Date: $date'),
          if (b['status'] == 'cancelled') pw.Text('CANCELLED', style: pw.TextStyle(color: PdfColors.red, fontWeight: pw.FontWeight.bold)),
        ]),
      ]),
      pw.Divider(color: green, thickness: 2),
      pw.Text('BILL TO', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
      pw.Text('${(b['party'] ?? '').toString().isEmpty ? 'Cash customer' : b['party']}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
      if (pg.isNotEmpty) pw.Text('GSTIN: $pg'),
      if (gstOn) pw.Text('Place of supply: $pos${gstStates[pos] != null ? '-${gstStates[pos]}' : ''}'),
      pw.SizedBox(height: 10),
      pw.TableHelper.fromTextArray(
        headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
        cellStyle: const pw.TextStyle(fontSize: 9),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
        cellAlignments: {0: pw.Alignment.centerLeft, 1: pw.Alignment.centerLeft},
        headers: ['#', 'Item', if (gstOn) 'HSN', 'Qty', 'Rate', if (gstOn) 'GST %', 'Taxable', if (gstOn) 'Tax'],
        data: [
          for (var i = 0; i < lines.length; i++)
            [
              '${i + 1}', '${lines[i]['name']}', if (gstOn) '${lines[i]['hsn'] ?? ''}',
              '${_q(numOf(lines[i]['qty']))} ${lines[i]['unit'] ?? ''}', _money.format(numOf(lines[i]['rate'])),
              if (gstOn) '${_q(numOf(lines[i]['gstRate']))}%', _money.format(numOf(lines[i]['amount'])), if (gstOn) _money.format(numOf(lines[i]['tax'])),
            ],
        ],
      ),
      pw.SizedBox(height: 8),
      pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Text('Taxable value  ${rs(numOf(b['taxable']))}'),
          if (gstOn && inter) pw.Text('IGST  ${rs(numOf(b['igst']))}'),
          if (gstOn && !inter) pw.Text('CGST  ${rs(numOf(b['cgst']))}'),
          if (gstOn && !inter) pw.Text('SGST  ${rs(numOf(b['sgst']))}'),
          if (numOf(b['roundOff']) != 0) pw.Text('Round off  ${rs(numOf(b['roundOff']))}'),
          pw.Text('Total  ${rs(numOf(b['total']))}', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.Text('Rupees ${amountInWords(numOf(b['total']))} Only', style: pw.TextStyle(fontStyle: pw.FontStyle.italic, fontSize: 9)),
        ]),
      ),
      pw.SizedBox(height: 24),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
        if (upi.isNotEmpty)
          pw.Row(children: [
            pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: upi, width: 90, height: 90),
            pw.SizedBox(width: 8),
            pw.Text('UPI: ${store.upi}\nScan to pay ${rs(numOf(b['total']))}', style: const pw.TextStyle(fontSize: 9)),
          ])
        else
          pw.SizedBox(),
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          if ('${b['note'] ?? ''}'.isNotEmpty) pw.Text('${b['note']}'),
          pw.Text('Computer-generated ${isInvoice ? 'invoice' : 'estimate'} · Munshi', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
          pw.SizedBox(height: 18),
          pw.Text('For ${store.shopName}'),
          pw.SizedBox(height: 18),
          pw.Text('Authorised signatory'),
        ]),
      ]),
    ],
  ));
  return doc.save();
}

Future<void> shareBillPdf(Map<String, dynamic> b) async {
  final bytes = await buildBillPdf(b);
  await Printing.sharePdf(bytes: bytes, filename: '${'${b['no']}'.replaceAll('/', '-')}.pdf');
}

String _q(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();
