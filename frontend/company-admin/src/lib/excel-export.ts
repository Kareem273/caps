import * as XLSX from 'xlsx';

type SheetData = {
  name: string;
  rows: Record<string, string | number | boolean | null | undefined>[];
};

function sanitizeSheetName(name: string): string {
  return name.replace(/[\\/?*[\]:]/g, '').slice(0, 31) || 'Sheet';
}

function buildSheet(rows: Record<string, string | number | boolean | null | undefined>[]): XLSX.WorkSheet {
  const safeRows = rows.length > 0 ? rows : [{ Info: 'No records available' }];
  const ws = XLSX.utils.json_to_sheet(safeRows);
  const keys = Object.keys(safeRows[0]);
  ws['!cols'] = keys.map((key) => {
    const maxLen = Math.max(
      key.length,
      ...safeRows.map((r) => String(r[key] ?? '').length),
    );
    return { wch: Math.min(48, Math.max(12, maxLen + 3)) };
  });
  return ws;
}

export function exportExcelSheet(
  fileName: string,
  sheetName: string,
  rows: Record<string, string | number | boolean | null | undefined>[],
): void {
  const wb = XLSX.utils.book_new();
  XLSX.utils.book_append_sheet(wb, buildSheet(rows), sanitizeSheetName(sheetName));
  XLSX.writeFile(wb, fileName.endsWith('.xlsx') ? fileName : `${fileName}.xlsx`);
}

export function exportExcelWorkbook(fileName: string, sheets: SheetData[]): void {
  const wb = XLSX.utils.book_new();
  for (const sheet of sheets) {
    XLSX.utils.book_append_sheet(wb, buildSheet(sheet.rows), sanitizeSheetName(sheet.name));
  }
  XLSX.writeFile(wb, fileName.endsWith('.xlsx') ? fileName : `${fileName}.xlsx`);
}
