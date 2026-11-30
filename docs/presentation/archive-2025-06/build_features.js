const {
  Document, Packer, Paragraph, TextRun, Table, TableRow, TableCell,
  Header, Footer, AlignmentType, LevelFormat, TableOfContents, HeadingLevel,
  BorderStyle, WidthType, ShadingType, VerticalAlign, PageNumber, PageBreak,
} = require("docx");
const fs = require("fs");

const FONT = "TH Sarabun New";
const BODY = 32;
const GREEN = "1B7A3D";
const DARKGREEN = "0F5C2E";
const AMBER = "B8860B";
const GREY = "555555";

const P = (text, o = {}) =>
  new Paragraph({
    spacing: { after: o.after ?? 120, line: 300, ...(o.spacing || {}) },
    alignment: o.align, indent: o.indent,
    children: Array.isArray(text) ? text
      : [new TextRun({ text, size: o.size ?? BODY, bold: o.bold, italics: o.italics, color: o.color })],
  });
const run = (text, o = {}) => new TextRun({ text, size: o.size ?? BODY, bold: o.bold, italics: o.italics, color: o.color });
const bullet = (text, level = 0) =>
  new Paragraph({ numbering: { reference: "bullets", level }, spacing: { after: 80, line: 300 },
    children: Array.isArray(text) ? text : [new TextRun({ text, size: BODY })] });
const num = (text, ref = "numbers") =>
  new Paragraph({ numbering: { reference: ref, level: 0 }, spacing: { after: 80, line: 300 },
    children: Array.isArray(text) ? text : [new TextRun({ text, size: BODY })] });

const H1 = (text) => new Paragraph({ heading: HeadingLevel.HEADING_1, pageBreakBefore: true,
  children: [new TextRun({ text, bold: true, size: 40, color: DARKGREEN, font: FONT })] });
const H2 = (text) => new Paragraph({ heading: HeadingLevel.HEADING_2, spacing: { before: 240, after: 120 },
  children: [new TextRun({ text, bold: true, size: 32, color: GREEN, font: FONT })] });
const H3 = (text) => new Paragraph({ spacing: { before: 160, after: 80 },
  children: [new TextRun({ text, bold: true, size: 30, color: AMBER, font: FONT })] });

const bd = { style: BorderStyle.SINGLE, size: 1, color: "BBBBBB" };
const borders = { top: bd, bottom: bd, left: bd, right: bd };
const cell = (content, { w, fill, bold, align, color } = {}) =>
  new TableCell({ borders, width: { size: w, type: WidthType.DXA },
    shading: fill ? { fill, type: ShadingType.CLEAR } : undefined,
    verticalAlign: VerticalAlign.CENTER, margins: { top: 60, bottom: 60, left: 120, right: 120 },
    children: (Array.isArray(content) ? content : [content]).map((t) =>
      new Paragraph({ alignment: align, spacing: { line: 280 },
        children: [new TextRun({ text: t, size: 28, bold, color })] })) });
const makeTable = (widths, headerRow, dataRows) =>
  new Table({ width: { size: widths.reduce((a, b) => a + b, 0), type: WidthType.DXA }, columnWidths: widths,
    rows: [
      new TableRow({ tableHeader: true, children: headerRow.map((h, i) =>
        cell(h, { w: widths[i], fill: GREEN, bold: true, color: "FFFFFF", align: AlignmentType.CENTER })) }),
      ...dataRows.map((r) => new TableRow({ children: r.map((c, i) =>
        cell(c, { w: widths[i], align: i === 0 ? AlignmentType.LEFT : AlignmentType.CENTER })) })) ] });

const doc = new Document({
  creator: "RiceSmart",
  styles: {
    default: { document: { run: { font: FONT, size: BODY } } },
    paragraphStyles: [
      { id: "Heading1", name: "Heading 1", basedOn: "Normal", next: "Normal", quickFormat: true,
        run: { size: 40, bold: true, font: FONT, color: DARKGREEN },
        paragraph: { spacing: { before: 240, after: 200 }, outlineLevel: 0 } },
      { id: "Heading2", name: "Heading 2", basedOn: "Normal", next: "Normal", quickFormat: true,
        run: { size: 32, bold: true, font: FONT, color: GREEN },
        paragraph: { spacing: { before: 180, after: 120 }, outlineLevel: 1 } },
    ],
  },
  numbering: {
    config: [
      { reference: "bullets", levels: [
        { level: 0, format: LevelFormat.BULLET, text: "•", alignment: AlignmentType.LEFT,
          style: { paragraph: { indent: { left: 720, hanging: 360 } } } },
        { level: 1, format: LevelFormat.BULLET, text: "–", alignment: AlignmentType.LEFT,
          style: { paragraph: { indent: { left: 1260, hanging: 360 } } } } ] },
      { reference: "numbers", levels: [
        { level: 0, format: LevelFormat.DECIMAL, text: "%1.", alignment: AlignmentType.LEFT,
          style: { paragraph: { indent: { left: 720, hanging: 360 } } } } ] },
      { reference: "steps", levels: [
        { level: 0, format: LevelFormat.DECIMAL, text: "ขั้นที่ %1", alignment: AlignmentType.LEFT,
          style: { paragraph: { indent: { left: 960, hanging: 600 } } } } ] },
      { reference: "obj", levels: [
        { level: 0, format: LevelFormat.DECIMAL, text: "%1)", alignment: AlignmentType.LEFT,
          style: { paragraph: { indent: { left: 720, hanging: 360 } } } } ] },
    ],
  },
  sections: [
    {
      properties: { page: { size: { width: 12240, height: 15840 }, margin: { top: 1440, right: 1440, bottom: 1440, left: 1440 } } },
      headers: { default: new Header({ children: [new Paragraph({ alignment: AlignmentType.RIGHT,
        border: { bottom: { style: BorderStyle.SINGLE, size: 4, color: GREEN, space: 4 } },
        children: [new TextRun({ text: "RiceSmart — ฟีเจอร์นวัตกรรมเพิ่มเติม", size: 22, color: GREY, font: FONT })] })] }) },
      footers: { default: new Footer({ children: [new Paragraph({ alignment: AlignmentType.CENTER,
        children: [new TextRun({ text: "หน้า ", size: 22, color: GREY, font: FONT }),
                   new TextRun({ children: [PageNumber.CURRENT], size: 22, color: GREY, font: FONT })] })] }) },
      children: [
        // ===== Title block =====
        new Paragraph({ spacing: { before: 200, after: 60 }, alignment: AlignmentType.CENTER,
          children: [new TextRun({ text: "🌾 RiceSmart", bold: true, size: 56, color: DARKGREEN, font: FONT })] }),
        new Paragraph({ spacing: { after: 40 }, alignment: AlignmentType.CENTER,
          children: [new TextRun({ text: "ฟีเจอร์นวัตกรรมเพิ่มเติม (Innovation Features)", bold: true, size: 36, color: GREEN, font: FONT })] }),
        new Paragraph({ spacing: { after: 200 }, alignment: AlignmentType.CENTER,
          children: [new TextRun({ text: "เอกสารประกอบการพัฒนาโครงงาน — ยกระดับจาก “เครื่องมือตั้งรับรายคน” สู่ “ระบบพยากรณ์เชิงรุกด้วยปัญญารวมหมู่”", size: 28, italics: true, color: GREY, font: FONT })] }),

        // ===== แนวคิด =====
        H1("๑. แนวคิดและเหตุผลของการเพิ่มฟีเจอร์"),
        P("ฟีเจอร์เดิมของ RiceSmart (ตรวจโรคจากภาพ ดูคำแนะนำ แชตบอท ดูอากาศ ดูประกาศ) ล้วนมีลักษณะเป็น “การตั้งรับ–รายบุคคล–เปิดดูข้อมูล” ซึ่งเป็นมาตรฐานที่แอปเกษตรทั่วไปมีอยู่แล้ว และยังไม่ได้แสดงศักยภาพด้านวิทยาการข้อมูล (Data Science) อย่างเต็มที่"),
        P("เอกสารนี้จึงเสนอฟีเจอร์นวัตกรรม ๓ รายการ ที่ยกระดับระบบด้วยการเปลี่ยนกรอบคิดสำคัญ ๓ ประการ ดังนี้"),
        makeTable([3000, 3180, 3180],
          ["เปลี่ยนจาก", "ไปเป็น", "ฟีเจอร์ที่ตอบโจทย์"],
          [
            ["ตั้งรับ (ตรวจหลังเป็นโรค)", "เชิงรุก (เตือนก่อนเกิด)", "พยากรณ์โรคจากสภาพอากาศ"],
            ["รายบุคคล", "ปัญญารวมหมู่ของชุมชน", "แผนที่เตือนภัยการระบาด"],
            ["เปิดดูข้อมูลดิบ", "ช่วยตัดสินใจที่ลดต้นทุนได้", "แถบเทียบสีใบแนะนำปุ๋ย"],
          ]),

        // ===== วัตถุประสงค์/ขอบเขตที่เพิ่ม =====
        H1("๒. วัตถุประสงค์และขอบเขตที่เพิ่มเติม"),
        H2("๒.๑ วัตถุประสงค์ที่เพิ่มเติม (เสริมของเดิม)"),
        num("เพื่อพัฒนาระบบเตือนภัยการระบาดของโรคข้าวเชิงพื้นที่ โดยใช้ข้อมูลการตรวจพบจากผู้ใช้ร่วมกัน (crowdsourced) ร่วมกับข้อมูลสภาพอากาศ", "obj"),
        num("เพื่อพัฒนาแบบจำลองพยากรณ์ความเสี่ยงการเกิดโรค จากตัวแปรสภาพอากาศล่วงหน้า เพื่อให้เกษตรกรป้องกันได้ก่อนการระบาด", "obj"),
        num("เพื่อพัฒนาระบบวิเคราะห์สีใบข้าวจากภาพถ่าย เทียบกับแถบมาตรฐาน (Leaf Color Chart) เพื่อแนะนำปริมาณปุ๋ยไนโตรเจนที่เหมาะสม", "obj"),
        H2("๒.๒ ขอบเขตที่เพิ่มเติม (ความสามารถใหม่)"),
        bullet("สมาชิกดูแผนที่ความร้อน (heatmap) แสดงจุดที่มีการระบาดของโรคในพื้นที่ใกล้เคียงแบบเรียลไทม์ได้"),
        bullet("ระบบแจ้งเตือนล่วงหน้าเมื่อผู้ใช้อยู่ในแนวเสี่ยงของการลามของโรค หรือเมื่อสภาพอากาศเอื้อต่อการเกิดโรค"),
        bullet("สมาชิกถ่ายภาพใบข้าวเพื่อรับคำแนะนำปริมาณปุ๋ยไนโตรเจนได้"),
        bullet("การส่งข้อมูลพิกัดเป็นแบบไม่ระบุตัวตน (anonymized) เพื่อรักษาความเป็นส่วนตัว"),

        // ============ ฟีเจอร์ 1 ============
        H1("๓. ฟีเจอร์ที่ ๑ — แผนที่เตือนภัยการระบาดเชิงพื้นที่"),
        P([run("Community Outbreak Early-Warning Map", { italics: true, color: GREY })]),
        H2("๓.๑ แนวคิด"),
        P("ทุกครั้งที่ผู้ใช้ตรวจพบโรคผ่านแอป ระบบจะบันทึกชนิดโรคพร้อมพิกัดโดยประมาณ (แบบไม่ระบุตัวตน) ลงฐานข้อมูลส่วนกลาง ข้อมูลการตรวจพบของผู้ใช้ทุกคนจะถูกนำมารวมและประมวลผลเป็น “แผนที่ความร้อน (heatmap)” แสดงบริเวณที่กำลังมีการระบาด จากนั้นระบบวิเคราะห์การเกาะกลุ่ม (clustering) เพื่อระบุจุดระบาด (hotspot) และคาดการณ์ทิศทางการลามโดยอ้างอิงทิศทางลมและความชื้น แล้วแจ้งเตือนผู้ใช้ที่อยู่ในแนวเสี่ยง"),
        P([run("จุดเด่น: ", { bold: true }), run("เปลี่ยนฟีเจอร์ “ประกาศโรคระบาด” ที่ผู้ดูแลต้องประกาศเอง ให้กลายเป็นระบบ ", {}), run("อัตโนมัติและพยากรณ์ล่วงหน้า", { bold: true, color: GREEN }), run(" ที่ขับเคลื่อนด้วยข้อมูลจริงจากผู้ใช้", {})]),
        H2("๓.๒ วิธีการทำงาน (Data Flow)"),
        num("ผู้ใช้ตรวจพบโรค → ระบบบันทึก {ชนิดโรค, พิกัดโดยประมาณ, เวลา} แบบไม่ระบุตัวตน", "steps"),
        num("รวมข้อมูลการตรวจพบทั้งหมดในช่วงเวลาล่าสุด แล้วสร้างแผนที่ความร้อน", "steps"),
        num("ใช้อัลกอริทึมจัดกลุ่มเชิงพื้นที่เพื่อระบุจุดระบาด (hotspot)", "steps"),
        num("ประเมินทิศทางการลามจากทิศทางลม/ความชื้น แล้วระบุพื้นที่เสี่ยงถัดไป", "steps"),
        num("แจ้งเตือนผู้ใช้ที่อยู่ในรัศมีเสี่ยงให้เฝ้าระวังและป้องกัน", "steps"),
        H2("๓.๓ เทคนิควิทยาการข้อมูลที่ใช้"),
        bullet("การจัดกลุ่มเชิงพื้นที่ (Spatial Clustering) เช่น DBSCAN เพื่อหา hotspot จากความหนาแน่นของจุดตรวจพบ"),
        bullet("การวิเคราะห์เชิงพื้นที่–เวลา (Spatio-temporal analysis) เพื่อดูแนวโน้มการขยายตัวตามเวลา"),
        bullet("การแสดงผลข้อมูลภูมิสารสนเทศ (Geospatial visualization / heatmap)"),
        H2("๓.๔ ข้อมูลและเครื่องมือที่ต้องใช้"),
        bullet("ฐานข้อมูลส่วนกลางสำหรับเก็บประวัติการตรวจพบ (เช่น Firebase / PostgreSQL+PostGIS)"),
        bullet("แผนที่และเลเยอร์ heatmap (เช่น Google Maps / Mapbox / flutter_map)"),
        bullet("ข้อมูลลมและความชื้นจาก Weather API ที่มีอยู่แล้วในระบบ"),

        // ============ ฟีเจอร์ 2 ============
        H1("๔. ฟีเจอร์ที่ ๒ — พยากรณ์ความเสี่ยงโรคจากสภาพอากาศ"),
        P([run("Weather-driven Disease Risk Forecast", { italics: true, color: GREY })]),
        H2("๔.๑ แนวคิด"),
        P("โรคข้าวหลายชนิดมีความสัมพันธ์ชัดเจนกับสภาพอากาศ เช่น โรคไหม้ (Rice Blast) ระบาดรุนแรงเมื่ออุณหภูมิอยู่ในช่วง 25–28 องศาเซลเซียส ความชื้นสัมพัทธ์สูง และมีน้ำค้าง/ใบเปียกต่อเนื่องหลายชั่วโมง ระบบจะนำพยากรณ์อากาศล่วงหน้า 5–7 วันมาคำนวณเป็น “ดัชนีความเสี่ยงโรค” แล้วแจ้งเตือนผู้ใช้ก่อนที่โรคจะเกิด เพื่อให้ป้องกันได้ทันท่วงที"),
        P([run("จุดเด่น: ", { bold: true }), run("เป็นการ ", {}), run("ป้องกันก่อนเกิดโรค (preventive)", { bold: true, color: GREEN }), run(" ไม่ใช่การตรวจหลังจากเป็นแล้ว ซึ่งเป็นสิ่งที่แอปตรวจโรคทั่วไปยังไม่มี", {})]),
        H2("๔.๒ เงื่อนไขสภาพอากาศที่เอื้อต่อการเกิดโรค"),
        makeTable([2700, 4200, 2460],
          ["โรค", "เงื่อนไขอากาศที่เสี่ยง", "ตัวแปรหลัก"],
          [
            ["โรคไหม้ (Blast)", "อุณหภูมิ 25–28°C, ความชื้น > 90%, ใบเปียก/น้ำค้างนาน, อากาศครึ้ม", "อุณหภูมิ, ความชื้น, ชั่วโมงใบเปียก"],
            ["โรคขอบใบแห้ง (BLB)", "อุณหภูมิ 25–34°C, ฝนตกหนัก/ลมแรง, น้ำท่วมขัง", "ฝน, ลม, ความชื้น"],
            ["โรคใบจุดสีน้ำตาล", "อากาศชื้นต่อเนื่อง ร่วมกับนาที่ขาดธาตุอาหาร", "ความชื้น, สุขภาพดิน"],
          ]),
        H2("๔.๓ หลักการของแบบจำลองดัชนีความเสี่ยง"),
        P("ระบบให้คะแนนความเสี่ยงจากการประเมินว่าค่าพยากรณ์อากาศแต่ละตัวเข้าใกล้ “ช่วงที่เอื้อต่อโรค” มากน้อยเพียงใด แล้วรวมเป็นคะแนนความเสี่ยงและจัดเป็นระดับสี เพื่อให้ผู้ใช้เข้าใจง่าย"),
        makeTable([2600, 3000, 3760],
          ["ระดับ", "ความหมาย", "คำแนะนำ"],
          [
            ["🟢 ต่ำ", "อากาศไม่เอื้อต่อโรค", "เฝ้าระวังตามปกติ"],
            ["🟡 ปานกลาง", "เริ่มมีปัจจัยเสี่ยง", "ตรวจแปลงถี่ขึ้น เตรียมสารป้องกัน"],
            ["🔴 สูง", "อากาศเอื้อต่อการระบาดมาก", "พ่นสารป้องกันล่วงหน้า / จัดการน้ำ"],
          ]),
        H2("๔.๔ เทคนิควิทยาการข้อมูลที่ใช้"),
        bullet("แบบจำลองดัชนีความเสี่ยง (Disease Risk Index) อิงเกณฑ์จากงานวิจัยโรคข้าว"),
        bullet("การวิเคราะห์อนุกรมเวลาของพยากรณ์อากาศ (time-series ของอุณหภูมิ/ความชื้น/ฝน)"),
        bullet("สามารถต่อยอดเป็นโมเดล Machine Learning เมื่อมีข้อมูลการระบาดจริงสะสมมากพอ"),

        // ============ ฟีเจอร์ 3 ============
        H1("๕. ฟีเจอร์ที่ ๓ — แถบเทียบสีใบดิจิทัล แนะนำปุ๋ย"),
        P([run("Digital Leaf Color Chart (LCC) for Nitrogen Recommendation", { italics: true, color: GREY })]),
        H2("๕.๑ แนวคิด"),
        P("แถบเทียบสีใบข้าว (Leaf Color Chart: LCC) เป็นเครื่องมือมาตรฐานของ IRRI ที่เกษตรกรใช้เทียบสีใบเพื่อตัดสินใจใส่ปุ๋ยไนโตรเจน โดยสีใบที่เขียวอ่อนบ่งชี้การขาดไนโตรเจน ส่วนสีเขียวเข้มบ่งชี้ว่ามีเพียงพอแล้ว ระบบนี้นำหลักการดังกล่าวมาทำเป็นดิจิทัล คือถ่ายภาพใบข้าว แล้ววิเคราะห์เฉดสีเขียวเทียบกับระดับมาตรฐาน เพื่อแนะนำปริมาณปุ๋ยที่เหมาะสม"),
        P([run("จุดเด่น: ", { bold: true }), run("ช่วย ", {}), run("ลดต้นทุนปุ๋ยและเพิ่มผลผลิต", { bold: true, color: GREEN }), run(" ตรงกับวัตถุประสงค์ “ลดต้นทุนและเพิ่มผลผลิต” ของโครงงาน และอ้างอิงเทคนิคเกษตรที่ได้รับการยอมรับระดับสากล", {})]),
        H2("๕.๒ วิธีการทำงาน (Data Flow)"),
        num("ผู้ใช้ถ่ายภาพใบข้าว (แนะนำถ่ายในแสงธรรมชาติ พร้อมแถบอ้างอิงสีเพื่อปรับเทียบ)", "steps"),
        num("ระบบแยกพื้นที่ใบออกจากพื้นหลัง (image segmentation)", "steps"),
        num("คำนวณค่าสีเฉลี่ยของใบ และปรับเทียบแสง (color calibration)", "steps"),
        num("จับคู่ค่าสีกับระดับ LCC (1–5)", "steps"),
        num("คำนวณและแสดงคำแนะนำปริมาณปุ๋ยไนโตรเจนตามระยะการเจริญเติบโต", "steps"),
        H2("๕.๓ ตัวอย่างเกณฑ์แนะนำปุ๋ย (ต้องปรับเทียบกับคำแนะนำกรมการข้าว)"),
        makeTable([2400, 3360, 3600],
          ["ระดับ LCC", "สีใบ / สถานะไนโตรเจน", "คำแนะนำเบื้องต้น"],
          [
            ["1–2", "เขียวอ่อน/เหลือง — ขาด N", "ใส่ปุ๋ยไนโตรเจนเพิ่ม (เช่น ยูเรีย)"],
            ["3", "เริ่มขาด N", "ใส่ปุ๋ยตามคำแนะนำของระยะนั้น"],
            ["4", "เขียวพอดี — N เพียงพอ", "ใส่ตามสูตรปกติ / ยังไม่ต้องเพิ่ม"],
            ["5", "เขียวเข้ม — N เกินพอ", "งดหรือชะลอการใส่ N (ลดเสี่ยงโรค/ต้นล้ม)"],
          ]),
        P("หมายเหตุ: ปริมาณปุ๋ยที่แน่นอน (กก./ไร่) ควรอ้างอิงคำแนะนำของกรมการข้าวและพันธุ์ข้าวที่ปลูก ระบบทำหน้าที่ช่วยวัดระดับสีใบให้แม่นยำและสม่ำเสมอแทนการเทียบด้วยตาเปล่า", { italics: true, color: GREY, spacing: { before: 100 } }),
        H2("๕.๔ เทคนิควิทยาการข้อมูลที่ใช้"),
        bullet("การประมวลผลภาพ (Image Processing) — segmentation แยกใบ และการวิเคราะห์ค่าสีในปริภูมิสี (เช่น HSV / Lab)"),
        bullet("การปรับเทียบสี (Color Calibration) เพื่อลดผลของแสงแวดล้อม"),
        bullet("การจับคู่ค่าสีกับระดับมาตรฐาน (classification / threshold mapping)"),

        // ============ สรุป ============
        H1("๖. สรุปคุณค่าเชิงนวัตกรรม"),
        H2("๖.๑ ตารางสรุปฟีเจอร์และเทคนิค Data Science"),
        makeTable([3000, 3180, 3180],
          ["ฟีเจอร์", "ความว้าว / จุดขาย", "เทคนิค Data Science"],
          [
            ["แผนที่เตือนภัยการระบาด", "ปัญญารวมหมู่ + พยากรณ์การลาม", "Spatial clustering, geospatial"],
            ["พยากรณ์โรคจากอากาศ", "ป้องกันก่อนโรคเกิด", "Risk index, time-series"],
            ["แถบเทียบสีใบแนะนำปุ๋ย", "ลดต้นทุนเป็นเงินจริง", "Image processing, color analysis"],
          ]),
        H2("๖.๒ ประเด็นที่ใช้ตอบคณะกรรมการได้"),
        bullet("ทั้งสามฟีเจอร์ตอบวัตถุประสงค์เดิมครบ (ตรวจจับเร็ว วางแผนได้ ตัดสินใจจากข้อมูล ลดต้นทุน เพิ่มผลผลิต)"),
        bullet("ยกระดับโครงงานจาก “แอปเปิดดูข้อมูล” เป็น “ระบบวิเคราะห์และพยากรณ์” ที่แสดงทักษะวิทยาการข้อมูลชัดเจน"),
        bullet("ทุกฟีเจอร์ต่อยอดจากข้อมูลและโครงสร้างที่ระบบมีอยู่แล้ว (การตรวจโรค + พยากรณ์อากาศ + ภาพถ่าย)"),
        bullet("รักษาแนวทางความเป็นส่วนตัว — ข้อมูลพิกัดเป็นแบบไม่ระบุตัวตน"),

        new Paragraph({ spacing: { before: 400 }, alignment: AlignmentType.CENTER,
          children: [new TextRun({ text: "— จบเอกสาร —", size: 28, color: GREY, font: FONT })] }),
      ],
    },
  ],
});

Packer.toBuffer(doc).then((buffer) => {
  fs.writeFileSync("RiceSmart_Features.docx", buffer);
  console.log("wrote RiceSmart_Features.docx");
});
