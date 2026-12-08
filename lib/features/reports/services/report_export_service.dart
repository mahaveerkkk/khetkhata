import 'dart:io';

import 'package:csv/csv.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/utilities/date_formatter.dart';
import '../../../core/utilities/money_formatter.dart';
import '../../../shared/models/accounting_models.dart';

class ReportExportService {
  ReportExportService._();

  static Future<File> exportCsv(ReportsData report) async {
    final rows = <List<dynamic>>[
      ['KhetKhata Financial Report'],
      ['Generated On', DateFormatter.short(DateTime.now())],
      [],
      ['Summary', 'Amount (INR)'],
      [
        'Cash Balance',
        MoneyFormatter.toEditableString(report.totalCashBalancePaise),
      ],
      [
        'Overall Income',
        MoneyFormatter.toEditableString(report.overallIncomePaise),
      ],
      [
        'Overall Expenses',
        MoneyFormatter.toEditableString(report.overallExpensesPaise),
      ],
      [
        'Total Farming Cost',
        MoneyFormatter.toEditableString(report.totalFarmingCostPaise),
      ],
      [
        'Outstanding Payables',
        MoneyFormatter.toEditableString(report.outstandingPayablesPaise),
      ],
      [
        'Amounts Receivable',
        MoneyFormatter.toEditableString(report.receivablesPaise),
      ],
      [],
      [
        'Farm-wise Report',
        'Cost',
        'Paid',
        'Outstanding',
        'Income',
        'Net Profit/Loss',
      ],
      ...report.farmSummaries.map(
        (f) => [
          f.farm.name,
          MoneyFormatter.toEditableString(f.totalCostPaise),
          MoneyFormatter.toEditableString(f.totalPaidPaise),
          MoneyFormatter.toEditableString(f.outstandingPaise),
          MoneyFormatter.toEditableString(f.totalIncomePaise),
          MoneyFormatter.toEditableString(f.netProfitPaise),
        ],
      ),
      [],
      ['Category-wise Farming Expenses', 'Amount (INR)'],
      ...report.categoryExpenses.map(
        (c) => [c.categoryName, MoneyFormatter.toEditableString(c.totalPaise)],
      ),
    ];

    final csvString = const ListToCsvConverter().convert(rows);
    final dir = await getTemporaryDirectory();
    final file = File(
      p.join(
        dir.path,
        'khetkhata_report_${DateFormatter.fileTimestamp(DateTime.now())}.csv',
      ),
    );
    return file.writeAsString(csvString, flush: true);
  }

  static Future<File> exportPdf(ReportsData report) async {
    final doc = pw.Document();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          pw.Header(
            level: 0,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'KhetKhata - Financial Report',
                  style: pw.TextStyle(
                    fontSize: 20,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  'Generated: ${DateFormatter.short(DateTime.now())}',
                  style: const pw.TextStyle(fontSize: 10),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Text(
            'Overall Summary',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: ['Metric', 'Amount'],
            data: [
              ['Cash Balance', _pdfMoney(report.totalCashBalancePaise)],
              ['Overall Income', _pdfMoney(report.overallIncomePaise)],
              ['Overall Expenses', _pdfMoney(report.overallExpensesPaise)],
              ['Total Farming Cost', _pdfMoney(report.totalFarmingCostPaise)],
              [
                'Outstanding Payables',
                _pdfMoney(report.outstandingPayablesPaise),
              ],
              ['Amounts Receivable', _pdfMoney(report.receivablesPaise)],
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'Farm-wise Summary',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          if (report.farmSummaries.isEmpty)
            pw.Text('No farms recorded.')
          else
            pw.TableHelper.fromTextArray(
              headers: ['Farm', 'Cost', 'Income', 'Net Profit/Loss'],
              data: report.farmSummaries
                  .map(
                    (f) => [
                      f.farm.name,
                      _pdfMoney(f.totalCostPaise),
                      _pdfMoney(f.totalIncomePaise),
                      _pdfMoney(f.netProfitPaise),
                    ],
                  )
                  .toList(),
            ),
          if (report.categoryExpenses.isNotEmpty) ...[
            pw.SizedBox(height: 16),
            pw.Text(
              'Category-wise Farming Expenses',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headers: ['Category', 'Amount'],
              data: report.categoryExpenses
                  .map((c) => [c.categoryName, _pdfMoney(c.totalPaise)])
                  .toList(),
            ),
          ],
        ],
      ),
    );

    final bytes = await doc.save();
    final dir = await getTemporaryDirectory();
    final file = File(
      p.join(
        dir.path,
        'khetkhata_report_${DateFormatter.fileTimestamp(DateTime.now())}.pdf',
      ),
    );
    return file.writeAsBytes(bytes, flush: true);
  }

  static String _pdfMoney(int paise) {
    final sign = paise < 0 ? '-' : '';
    final abs = paise.abs();
    final rupees = abs ~/ 100;
    final rem = abs % 100;
    return rem == 0
        ? '${sign}INR $rupees'
        : '${sign}INR $rupees.${rem.toString().padLeft(2, '0')}';
  }
}
