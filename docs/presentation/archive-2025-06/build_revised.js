const {
  Document, Packer, Paragraph, TextRun, Table, TableRow, TableCell,
  Header, Footer, AlignmentType, LevelFormat, TableOfContents, HeadingLevel,
  BorderStyle, WidthType, ShadingType, VerticalAlign, PageNumber,
} = require("docx");
const fs = require("fs");

const FONT = "TH Sarabun New";
const BODY = 32;
const GREEN = "1B7A3D";
const DARKGREEN = "0F5C2E";
const AMBER = "9C6A00";
const GREY = "555555";
const LIGHT = "F0F6F1";

const run = (text, o = {}) => new TextRun({ text, size: o.size ?? BODY, bold: o.bold, italics: o.italics, color: o.color, font: FONT });
const P = (text, o = {}) => new Paragraph({ spacing: { after: o.after ?? 120, line: 300, ...(o.spacing || {}) },
  alignment: o.align,
  children: Array.isArray(text) ? text : [new TextRun({ text, size: o.size ?? BODY, bold: o.bold, italics: o.italics, color: o.color, font: FONT })] });
const bullet = (text, level = 0) => new Paragraph({ numbering: { reference: "bullets", level }, spacing: { after: 70, line: 300 },
  children: Array.isArray(text) ? text : [new TextRun({ text, size: BODY, font: FONT })] });
const num = (text, ref = "numbers") => new Paragraph({ numbering: { reference: ref, level: 0 }, spacing: { after: 70, line: 300 },
  children: Array.isArray(text) ? text : [new TextRun({ text, size: BODY, font: FONT })] });
const step = (text) => new Paragraph({ numbering: { reference: "steps", level: 0 }, spacing: { after: 70, line: 300 },
  children: Array.isArray(text) ? text : [new TextRun({ text, size: BODY, font: FONT })] });

const H1 = (text) => new Paragraph({ heading: HeadingLevel.HEADING_1, pageBreakBefore: true,
  children: [new TextRun({ text, bold: true, size: 40, color: DARKGREEN, font: FONT })] });
const H2 = (text) => new Paragraph({ heading: HeadingLevel.HEADING_2, spacing: { before: 220, after: 110 },
  children: [new TextRun({ text, bold: true, size: 32, color: GREEN, font: FONT })] });
const H3 = (text) => new Paragraph({ spacing: { before: 150, after: 70 },
  children: [new TextRun({ text, bold: true, size: 30, color: AMBER, font: FONT })] });

const bd = { style: BorderStyle.SINGLE, size: 1, color: "BBBBBB" };
const borders = { top: bd, bottom: bd, left: bd, right: bd };
const cell = (content, { w, fill, bold, align, color } = {}) =>
  new TableCell({ borders, width: { size: w, type: WidthType.DXA },
    shading: fill ? { fill, type: ShadingType.CLEAR } : undefined,
    verticalAlign: VerticalAlign.CENTER, margins: { top: 60, bottom: 60, left: 120, right: 120 },
    children: (Array.isArray(content) ? content : [content]).map((t) =>
      new Paragraph({ alignment: align, spacing: { line: 280 },
        children: [new TextRun({ text: t, size: 28, bold, color, font: FONT })] })) });
const makeTable = (widths, headerRow, dataRows) =>
  new Table({ width: { size: widths.reduce((a, b) => a + b, 0), type: WidthType.DXA }, columnWidths: widths,
    rows: [
      new TableRow({ tableHeader: true, children: headerRow.map((h, i) =>
        cell(h, { w: widths[i], fill: GREEN, bold: true, color: "FFFFFF", align: AlignmentType.CENTER })) }),
      ...dataRows.map((r) => new TableRow({ children: r.map((c, i) =>
        cell(c, { w: widths[i], align: i === 0 ? AlignmentType.LEFT : AlignmentType.CENTER })) })) ] });

// callout box
const callout = (title, lines) =>
  new Table({ width: { size: 9360, type: WidthType.DXA }, columnWidths: [9360],
    rows: [ new TableRow({ children: [ new TableCell({
      width: { size: 9360, type: WidthType.DXA }, shading: { fill: LIGHT, type: ShadingType.CLEAR },
      borders: { top: { style: BorderStyle.NONE }, bottom: { style: BorderStyle.NONE }, right: { style: BorderStyle.NONE },
        left: { style: BorderStyle.SINGLE, size: 18, color: GREEN } },
      margins: { top: 120, bottom: 120, left: 200, right: 160 },
      children: [ new Paragraph({ spacing: { after: 80 }, children: [new TextRun({ text: title, bold: true, size: 30, color: DARKGREEN, font: FONT })] }),
        ...lines.map((t) => new Paragraph({ spacing: { after: 60, line: 300 }, children: [new TextRun({ text: t, size: BODY, font: FONT })] })) ],
    }) ] }) ] });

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
  numbering: { config: [
    { reference: "bullets", levels: [
      { level: 0, format: LevelFormat.BULLET, text: "•", alignment: AlignmentType.LEFT,
        style: { paragraph: { indent: { left: 720, hanging: 360 } } } },
      { level: 1, format: LevelFormat.BULLET, text: "–", alignment: AlignmentType.LEFT,
        style: { paragraph: { indent: { left: 1260, hanging: 360 } } } } ] },
    { reference: "numbers", levels: [
      { level: 0, format: LevelFormat.DECIMAL, text: "%1.", alignment: AlignmentType.LEFT,
        style: { paragraph: { indent: { left: 720, hanging: 360 } } } } ] },
    { reference: "obj", levels: [
      { level: 0, format: LevelFormat.DECIMAL, text: "%1)", alignment: AlignmentType.LEFT,
        style: { paragraph: { indent: { left: 720, hanging: 360 } } } } ] },
    { reference: "steps", levels: [
      { level: 0, format: LevelFormat.DECIMAL, text: "ขั้นที่ %1", alignment: AlignmentType.LEFT,
        style: { paragraph: { indent: { left: 1080, hanging: 720 } } } } ] },
  ] },
  sections: [{
    properties: { page: { size: { width: 12240, height: 15840 }, margin: { top: 1440, right: 1440, bottom: 1440, left: 1440 } } },
    headers: { default: new Header({ children: [new Paragraph({ alignment: AlignmentType.RIGHT,
      border: { bottom: { style: BorderStyle.SINGLE, size: 4, color: GREEN, space: 4 } },
      children: [new TextRun({ text: "RiceSmart — ฉบับปรับปรุงตาม Feedback อาจารย์", size: 22, color: GREY, font: FONT })] })] }) },
    footers: { default: new Footer({ children: [new Paragraph({ alignment: AlignmentType.CENTER,
      children: [new TextRun({ text: "หน้า ", size: 22, color: GREY, font: FONT }),
                 new TextRun({ children: [PageNumber.CURRENT], size: 22, color: GREY, font: FONT })] })] }) },
    children: [
      new Paragraph({ spacing: { before: 100, after: 40 }, alignment: AlignmentType.CENTER,
        children: [new TextRun({ text: "🌾 RiceSmart", bold: true, size: 52, color: DARKGREEN, font: FONT })] }),
      new Paragraph({ spacing: { after: 40 }, alignment: AlignmentType.CENTER,
        children: [new TextRun({ text: "เอกสารโครงงานฉบับปรับปรุง", bold: true, size: 34, color: GREEN, font: FONT })] }),
      new Paragraph({ spacing: { after: 200 }, alignment: AlignmentType.CENTER,
        children: [new TextRun({ text: "ปรับตามข้อเสนอแนะอาจารย์: เทรนโมเดลเอง (ไม่พึ่ง API) + ยกระดับบทบาทแอดมิน", size: 28, italics: true, color: GREY, font: FONT })] }),

      new Paragraph({ spacing: { after: 120 }, children: [new TextRun({ text: "สารบัญ", bold: true, size: 36, color: DARKGREEN, font: FONT })] }),
      new TableOfContents("สารบัญ", { hyperlink: true, headingStyleRange: "1-2" }),

      // ===== 1. สรุปการปรับปรุง =====
      H1("๑. สรุปสิ่งที่ปรับปรุง (ตอบข้อเสนอแนะอาจารย์)"),
      P("อาจารย์ให้ข้อเสนอแนะสำคัญ 2 ประเด็น คือ (1) โครงงานยังเหมือนการนำ AI สำเร็จรูปผ่าน API มาใช้ ไม่ได้แสดงงานที่พัฒนาเอง และ (2) ฟังก์ชันให้แอดมินพิมพ์ประกาศโรคระบาดเองนั้นซ้ำซ้อนและไม่เกิดคุณค่า เอกสารนี้ปรับปรุงโครงงานเพื่อตอบทั้งสองประเด็น โดยยังคงฟังก์ชันเดิมไว้ทั้งหมด"),
      makeTable([3120, 3120, 3120],
        ["ประเด็น", "ของเดิม", "ฉบับปรับปรุง"],
        [
          ["โมเดลตรวจโรค", "ใช้ AI/โมเดลสำเร็จรูปผ่าน API", "เทรนโมเดลด้วยตนเอง (สร้างชุดข้อมูล + เทรน + วัดผลเอง)"],
          ["บทบาท Claude/Gemini", "เป็นแกนหลักของการวิเคราะห์", "ลดเป็น “ความเห็นที่สอง” แบบทางเลือกเท่านั้น"],
          ["บทบาทแอดมิน", "พิมพ์ประกาศโรคระบาดเอง", "ควบคุมคุณภาพ + ติดป้ายข้อมูล (Active Learning)"],
          ["การแจ้งเตือนระบาด", "แอดมินประกาศเอง", "ระบบตรวจจับอัตโนมัติ แล้วแอดมินยืนยัน"],
        ]),
      callout("ใจความสำคัญที่ใช้ตอบกรรมการ", [
        "“หัวใจของวิทยานิพนธ์คือโมเดลตรวจโรคที่ดิฉันสร้างชุดข้อมูล เทรน และวัดผลด้วยตนเอง ส่วน AI ภายนอกเป็นเพียงตัวเลือกเสริม และแอดมินทำหน้าที่ควบคุมคุณภาพในวงจรการเรียนรู้ต่อเนื่อง (Active Learning) ไม่ใช่การพิมพ์ข่าว”",
      ]),

      // ===== 2. วัตถุประสงค์ =====
      H1("๒. วัตถุประสงค์ (ปรับปรุง)"),
      num("เพื่อพัฒนาแบบจำลองการเรียนรู้เชิงลึก (Deep Learning) สำหรับจำแนกโรคและศัตรูพืชของข้าวจากภาพถ่าย โดยสร้างชุดข้อมูล ฝึกฝน และประเมินผลด้วยตนเอง", "obj"),
      num("เพื่อนำโมเดลที่พัฒนาไปใช้งานบนอุปกรณ์มือถือ (on-device) ให้ทำงานได้แม้ไม่มีอินเทอร์เน็ต", "obj"),
      num("เพื่อออกแบบระบบตรวจจับการระบาดของโรคเชิงพื้นที่แบบอัตโนมัติจากข้อมูลผู้ใช้", "obj"),
      num("เพื่อออกแบบวงจรการเรียนรู้ต่อเนื่อง (Active Learning) โดยมีแอดมินเป็นผู้ควบคุมคุณภาพและติดป้ายข้อมูลเพื่อพัฒนาโมเดลให้แม่นยำขึ้น", "obj"),
      num("เพื่อช่วยให้เกษตรกรตัดสินใจจากข้อมูล ลดต้นทุน และเพิ่มผลผลิต", "obj"),

      // ===== 3. ผู้เกี่ยวข้องและฟังก์ชัน =====
      H1("๓. ผู้เกี่ยวข้องกับระบบและฟังก์ชัน (Use Case)"),
      H2("๓.๑ ผู้ใช้งานทั่วไป / สมาชิก (เกษตรกร) — คงฟังก์ชันเดิม"),
      bullet("สมัครสมาชิก / เข้าสู่ระบบ"),
      bullet("ถ่ายภาพเพื่อตรวจจับโรคและแมลงศัตรูพืช (ด้วยโมเดลที่เทรนเอง)"),
      bullet("ดูผลวิเคราะห์ (ชื่อโรค / ระดับความรุนแรง) และคำแนะนำการรักษา"),
      bullet("ขอความเห็นที่สองจาก AI คลาวด์ (ทางเลือก, opt-in)"),
      bullet("ใช้งานแชตบอท “พัสดี” สอบถามเรื่องการปลูกข้าว"),
      bullet("ดูข้อมูลสภาพอากาศและพยากรณ์ผลผลิตในพื้นที่ของตน"),
      bullet([run("ดูแผนที่/แจ้งเตือนการระบาดของโรค ", {}), run("(สร้างอัตโนมัติจากข้อมูลผู้ใช้)", { italics: true, color: GREY })]),
      bullet([run("รายงานเมื่อผลตรวจไม่ถูกต้อง ", { }), run("(ป้อนเข้าวงจร Active Learning)", { italics: true, color: GREY })]),

      H2("๓.๒ แอดมิน — บทบาทใหม่ (ควบคุมคุณภาพ ไม่ใช่พิมพ์ข่าว)"),
      bullet("เข้าสู่ระบบ"),
      bullet([run("ยืนยัน/ปฏิเสธการแจ้งเตือนการระบาด", { bold: true }), run(" ที่ระบบตรวจจับได้อัตโนมัติ ก่อนกระจายให้ผู้ใช้ (กัน false alarm)", {})]),
      bullet([run("ตรวจสอบและติดป้าย (label) ภาพ", { bold: true }), run(" ที่ผู้ใช้รายงานว่าผลผิด หรือที่โมเดลไม่มั่นใจ เพื่อใช้เป็นข้อมูลเทรนรอบใหม่", {})]),
      bullet([run("จัดการฐานความรู้", { bold: true }), run(" ข้อมูลโรค วิธีรักษา และคำแนะนำการจัดการ", {})]),
      bullet([run("ดู Dashboard สถิติ", { bold: true }), run(" การตรวจพบโรครายพื้นที่/ช่วงเวลา และภาพรวมความแม่นยำของระบบ", {})]),

      // ===== 4. การพัฒนาโมเดลเอง (CORE) =====
      H1("๔. การพัฒนาโมเดลตรวจโรคด้วยตนเอง (หัวใจของวิทยานิพนธ์)"),
      P("ส่วนนี้คือเนื้อหาหลักที่แสดงทักษะวิทยาการข้อมูล แทนที่การเรียกใช้โมเดลสำเร็จรูปผ่าน API ทั้งหมดเป็นงานที่ผู้พัฒนาดำเนินการเอง"),
      H2("๔.๑ การเตรียมชุดข้อมูล (Dataset)"),
      step("รวบรวมภาพโรคข้าว จากการถ่ายภาคสนามเอง ร่วมกับชุดข้อมูลสาธารณะ (เช่น ชุดข้อมูลโรคใบข้าวบน Kaggle / Mendeley)"),
      step("จัดหมวดหมู่ตามชนิดโรค เช่น โรคไหม้ โรคขอบใบแห้ง โรคใบจุดสีน้ำตาล โรคกาบใบแห้ง และใบข้าวปกติ"),
      step("ทำความสะอาดข้อมูล: คัดภาพเบลอ/ซ้ำ ปรับขนาดภาพให้เท่ากัน (เช่น 224×224)"),
      step("เพิ่มความหลากหลายของข้อมูล (Data Augmentation): หมุน พลิก ปรับความสว่าง ซูม เพื่อลด overfitting"),
      step("แบ่งข้อมูลเป็นชุดฝึก / ตรวจสอบ / ทดสอบ (เช่น 70% / 15% / 15%)"),
      H2("๔.๒ การฝึกโมเดล (Model Training)"),
      bullet("ใช้สถาปัตยกรรม CNN ด้วยเทคนิค Transfer Learning จากโมเดลที่เหมาะกับมือถือ เช่น MobileNetV2 หรือ EfficientNet-Lite"),
      bullet("ปรับแต่ง (fine-tune) ชั้นบนสุดให้เข้ากับชนิดโรคข้าวของเรา"),
      bullet("ปรับค่าไฮเปอร์พารามิเตอร์ (learning rate, batch size, epochs) และเปรียบเทียบผลเพื่อเลือกตัวที่ดีที่สุด"),
      H2("๔.๓ การประเมินผลโมเดล (Evaluation)"),
      P("วัดผลด้วยตัวชี้วัดมาตรฐานบนชุดทดสอบ เพื่อพิสูจน์ว่าผู้พัฒนาประเมินโมเดลด้วยตนเอง"),
      makeTable([3120, 6240],
        ["ตัวชี้วัด", "ความหมาย"],
        [
          ["Accuracy", "ความถูกต้องโดยรวม"],
          ["Precision / Recall / F1", "ความแม่นยำ/ความครอบคลุมของแต่ละชนิดโรค"],
          ["Confusion Matrix", "ตารางแสดงว่าโมเดลสับสนระหว่างโรคใดบ้าง"],
        ]),
      H2("๔.๔ การนำไปใช้บนมือถือ (Deployment)"),
      step("แปลงโมเดลที่ฝึกแล้วเป็นไฟล์ TensorFlow Lite (.tflite) พร้อมทำ quantization เพื่อลดขนาดและเพิ่มความเร็ว"),
      step("ฝังไฟล์โมเดลในแอป Flutter เพื่อให้ประมวลผลบนเครื่องได้โดยไม่ต้องใช้อินเทอร์เน็ต"),
      callout("บทบาทของ AI ภายนอก (Claude/Gemini) หลังปรับปรุง", [
        "ใช้เป็นเพียง “ความเห็นที่สอง” แบบทางเลือก เมื่อผู้ใช้ต้องการยืนยันผลเพิ่มเติมเท่านั้น — ไม่ใช่แกนหลักของการวิเคราะห์อีกต่อไป",
      ]),

      // ===== 5. Active Learning =====
      H1("๕. วงจรการเรียนรู้ต่อเนื่องและบทบาทแอดมิน (Active Learning)"),
      P("จุดเด่นเชิงนวัตกรรมคือ ระบบไม่ได้หยุดนิ่งหลังเทรนเสร็จ แต่เก่งขึ้นเรื่อย ๆ จากการใช้งานจริง โดยมีแอดมินเป็นผู้ควบคุมคุณภาพในวงจร"),
      H2("๕.๑ ขั้นตอนของวงจร"),
      step("ผู้ใช้ถ่ายภาพ → โมเดล (ที่เราเทรนเอง) ทำนายผล"),
      step("หากผู้ใช้กด “ผลไม่ถูกต้อง” หรือโมเดลมีความมั่นใจต่ำ ภาพจะเข้าคิวรอตรวจสอบ"),
      step("แอดมินตรวจสอบและติดป้ายชนิดโรคที่ถูกต้อง"),
      step("ภาพและป้ายใหม่ถูกเก็บเป็นชุดข้อมูลสำหรับเทรนรอบถัดไป"),
      step("เทรนโมเดลซ้ำด้วยข้อมูลที่มากขึ้น → โมเดลแม่นยำขึ้น → วนกลับไปขั้นที่ ๑"),
      H2("๕.๒ คุณค่าที่ได้"),
      bullet("โมเดลพัฒนาความแม่นยำได้เองตามการใช้งานจริง (ไม่หยุดนิ่ง)"),
      bullet("แอดมินมีบทบาทที่มีความหมายและจำเป็น — เป็นผู้ควบคุมคุณภาพข้อมูล ไม่ใช่ผู้พิมพ์ข่าว"),
      bullet("แสดงแนวคิด Human-in-the-loop ซึ่งเป็นหัวข้อที่ได้รับการยอมรับในงานวิทยาการข้อมูล"),

      // ===== 6. ระบบแจ้งเตือนระบาดอัตโนมัติ =====
      H1("๖. ระบบตรวจจับการระบาดอัตโนมัติ (แทนการพิมพ์ประกาศ)"),
      P("แทนที่แอดมินจะพิมพ์ประกาศเอง ระบบจะตรวจจับการระบาดจากข้อมูลการตรวจพบจริงของผู้ใช้ ทำให้ได้ข้อมูลที่ทันเหตุการณ์และเจาะจงพื้นที่กว่าการประกาศระดับจังหวัด"),
      H2("๖.๑ หลักการทำงาน"),
      step("รวบรวมการตรวจพบโรค {ชนิดโรค, พิกัดโดยประมาณ, เวลา} แบบไม่ระบุตัวตน"),
      step("เมื่อพบโรคชนิดเดียวกันเกินเกณฑ์ที่กำหนด (เช่น ≥ N ครั้ง ในรัศมี X กม. ภายใน Y วัน) ระบบจะระบุว่าเป็น “จุดระบาด” (อาศัยเทคนิค spatial clustering)"),
      step("แอดมินยืนยันความถูกต้องก่อนกระจายการแจ้งเตือน"),
      step("ระบบแจ้งเตือนผู้ใช้ในพื้นที่เสี่ยงให้เฝ้าระวังและป้องกัน"),
      callout("ตอบคำถาม “ทำไมไม่ใช้ข่าวจากกรมการข้าว”", [
        "ประกาศของหน่วยงานมักเป็นระดับจังหวัดและล่าช้าหลายวัน แต่ระบบนี้ตรวจจับได้ถึงระดับพื้นที่ย่อยและทันเหตุการณ์ เพราะมาจากการตรวจพบจริงของเกษตรกรในพื้นที่ จึงเป็นข้อมูลที่ไม่มีแหล่งอื่นให้",
      ]),

      // ===== 7. สรุป =====
      H1("๗. สรุปคุณค่าของฉบับปรับปรุง"),
      makeTable([3120, 3120, 3120],
        ["องค์ประกอบ", "ทำเองหรือไม่", "เทคนิค/แนวคิด"],
        [
          ["โมเดลตรวจโรค", "เทรน + วัดผลเอง", "CNN, Transfer Learning"],
          ["ตรวจจับการระบาด", "ออกแบบอัลกอริทึมเอง", "Spatial Clustering"],
          ["วงจรพัฒนาโมเดล", "ออกแบบเอง", "Active Learning / Human-in-the-loop"],
          ["พยากรณ์ผลผลิต/โรค", "สร้างแบบจำลองเอง", "Statistical / Risk Index"],
          ["แถบเทียบสีใบ", "ออกแบบการวิเคราะห์เอง", "Image Processing"],
        ]),
      P("ฉบับปรับปรุงนี้เปลี่ยนโครงงานจาก “การนำ AI สำเร็จรูปมาต่อกัน” เป็น “การพัฒนาและประเมินแบบจำลองด้วยตนเอง พร้อมระบบที่พัฒนาตัวเองได้” ซึ่งตอบข้อเสนอแนะของอาจารย์ได้ครบทั้งเรื่องความเป็นเจ้าของผลงานและบทบาทที่มีคุณค่าของแอดมิน", { spacing: { before: 140 } }),

      new Paragraph({ spacing: { before: 300 }, alignment: AlignmentType.CENTER,
        children: [new TextRun({ text: "— จบเอกสาร —", size: 28, color: GREY, font: FONT })] }),
    ],
  }],
});

Packer.toBuffer(doc).then((buffer) => {
  fs.writeFileSync("RiceSmart_Revised.docx", buffer);
  console.log("wrote RiceSmart_Revised.docx");
});
