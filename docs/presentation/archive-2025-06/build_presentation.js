const {
  Document, Packer, Paragraph, TextRun, Table, TableRow, TableCell,
  Header, Footer, AlignmentType, LevelFormat, TabStopType, TabStopPosition,
  TableOfContents, HeadingLevel, BorderStyle, WidthType, ShadingType,
  VerticalAlign, PageNumber, PageBreak,
} = require("docx");
const fs = require("fs");

// ---- Thai academic styling --------------------------------------------------
const FONT = "TH Sarabun New"; // Thai gov. thesis standard; Word falls back gracefully
const BODY = 32;   // 16pt
const GREEN = "1B7A3D";
const DARKGREEN = "0F5C2E";
const GREY = "555555";

const P = (text, opts = {}) =>
  new Paragraph({
    spacing: { after: opts.after ?? 120, line: 300, ...(opts.spacing || {}) },
    alignment: opts.align,
    indent: opts.indent,
    children: Array.isArray(text)
      ? text
      : [new TextRun({ text, size: opts.size ?? BODY, bold: opts.bold, italics: opts.italics, color: opts.color })],
  });

const bullet = (text, level = 0) =>
  new Paragraph({
    numbering: { reference: "bullets", level },
    spacing: { after: 80, line: 300 },
    children: Array.isArray(text) ? text : [new TextRun({ text, size: BODY })],
  });

const num = (text, ref = "numbers") =>
  new Paragraph({
    numbering: { reference: ref, level: 0 },
    spacing: { after: 80, line: 300 },
    children: Array.isArray(text) ? text : [new TextRun({ text, size: BODY })],
  });

const run = (text, opts = {}) =>
  new TextRun({ text, size: opts.size ?? BODY, bold: opts.bold, italics: opts.italics, color: opts.color });

const H1 = (text) =>
  new Paragraph({ heading: HeadingLevel.HEADING_1, pageBreakBefore: true,
    children: [new TextRun({ text, bold: true, size: 40, color: DARKGREEN, font: FONT })] });

const H2 = (text) =>
  new Paragraph({ heading: HeadingLevel.HEADING_2, spacing: { before: 240, after: 120 },
    children: [new TextRun({ text, bold: true, size: 32, color: GREEN, font: FONT })] });

// Table helpers
const border = { style: BorderStyle.SINGLE, size: 1, color: "BBBBBB" };
const borders = { top: border, bottom: border, left: border, right: border };
const cell = (content, { w, fill, bold, align, color } = {}) =>
  new TableCell({
    borders,
    width: { size: w, type: WidthType.DXA },
    shading: fill ? { fill, type: ShadingType.CLEAR } : undefined,
    verticalAlign: VerticalAlign.CENTER,
    margins: { top: 60, bottom: 60, left: 120, right: 120 },
    children: (Array.isArray(content) ? content : [content]).map((t) =>
      new Paragraph({ alignment: align,
        children: [new TextRun({ text: t, size: 30, bold, color })] })),
  });

const makeTable = (widths, headerRow, dataRows) =>
  new Table({
    width: { size: widths.reduce((a, b) => a + b, 0), type: WidthType.DXA },
    columnWidths: widths,
    rows: [
      new TableRow({ tableHeader: true, children: headerRow.map((h, i) =>
        cell(h, { w: widths[i], fill: GREEN, bold: true, color: "FFFFFF", align: AlignmentType.CENTER })) }),
      ...dataRows.map((r) => new TableRow({ children: r.map((c, i) =>
        cell(c, { w: widths[i], align: i === 0 ? AlignmentType.LEFT : AlignmentType.CENTER })) })),
    ],
  });

// ---- Document ---------------------------------------------------------------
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
          style: { paragraph: { indent: { left: 1260, hanging: 360 } } } },
      ] },
      { reference: "numbers", levels: [
        { level: 0, format: LevelFormat.DECIMAL, text: "%1.", alignment: AlignmentType.LEFT,
          style: { paragraph: { indent: { left: 720, hanging: 360 } } } },
      ] },
      { reference: "obj", levels: [
        { level: 0, format: LevelFormat.DECIMAL, text: "%1)", alignment: AlignmentType.LEFT,
          style: { paragraph: { indent: { left: 720, hanging: 360 } } } },
      ] },
    ],
  },
  sections: [
    // ============ COVER ============
    {
      properties: { page: { size: { width: 12240, height: 15840 }, margin: { top: 1440, right: 1440, bottom: 1440, left: 1440 } } },
      children: [
        new Paragraph({ spacing: { before: 1600, after: 0 }, alignment: AlignmentType.CENTER,
          children: [new TextRun({ text: "🌾", size: 120 })] }),
        new Paragraph({ spacing: { before: 200, after: 80 }, alignment: AlignmentType.CENTER,
          children: [new TextRun({ text: "RiceSmart", bold: true, size: 72, color: DARKGREEN, font: FONT })] }),
        new Paragraph({ spacing: { after: 80 }, alignment: AlignmentType.CENTER,
          children: [new TextRun({ text: "แอปพลิเคชันผู้ช่วยอัจฉริยะสำหรับชาวนาไทย", bold: true, size: 40, color: GREEN, font: FONT })] }),
        new Paragraph({ spacing: { after: 600 }, alignment: AlignmentType.CENTER,
          children: [new TextRun({ text: "ตรวจโรคข้าว · พยากรณ์ผลผลิต · พยากรณ์อากาศ ด้วย AI บนอุปกรณ์", size: 30, italics: true, color: GREY, font: FONT })] }),
        new Paragraph({ spacing: { before: 400, after: 80 }, alignment: AlignmentType.CENTER,
          children: [new TextRun({ text: "เอกสารประกอบการนำเสนอ", size: 32, font: FONT })] }),
        new Paragraph({ spacing: { after: 80 }, alignment: AlignmentType.CENTER,
          children: [new TextRun({ text: "การสอบป้องกันวิทยานิพนธ์", bold: true, size: 32, font: FONT })] }),
        new Paragraph({ spacing: { before: 1200, after: 60 }, alignment: AlignmentType.CENTER,
          children: [new TextRun({ text: "ผู้จัดทำ: ____________________________", size: 30, font: FONT })] }),
        new Paragraph({ spacing: { after: 60 }, alignment: AlignmentType.CENTER,
          children: [new TextRun({ text: "อาจารย์ที่ปรึกษา: ____________________________", size: 30, font: FONT })] }),
        new Paragraph({ spacing: { before: 400 }, alignment: AlignmentType.CENTER,
          children: [new TextRun({ text: "พ.ศ. ๒๕๖๙", size: 30, color: GREY, font: FONT })] }),
      ],
    },
    // ============ BODY ============
    {
      properties: { page: { size: { width: 12240, height: 15840 }, margin: { top: 1440, right: 1440, bottom: 1440, left: 1440 } } },
      headers: { default: new Header({ children: [new Paragraph({
        alignment: AlignmentType.RIGHT,
        border: { bottom: { style: BorderStyle.SINGLE, size: 4, color: GREEN, space: 4 } },
        children: [new TextRun({ text: "RiceSmart — เอกสารนำเสนอวิทยานิพนธ์", size: 22, color: GREY, font: FONT })] })] }) },
      footers: { default: new Footer({ children: [new Paragraph({
        alignment: AlignmentType.CENTER,
        children: [new TextRun({ text: "หน้า ", size: 22, color: GREY, font: FONT }),
                   new TextRun({ children: [PageNumber.CURRENT], size: 22, color: GREY, font: FONT })] })] }) },
      children: [
        // ---- TOC ----
        new Paragraph({ spacing: { after: 160 }, children: [new TextRun({ text: "สารบัญ", bold: true, size: 40, color: DARKGREEN, font: FONT })] }),
        new TableOfContents("สารบัญ", { hyperlink: true, headingStyleRange: "1-2" }),

        // ================= บทที่ 1 =================
        H1("บทที่ ๑  บทนำ"),
        H2("๑.๑ ที่มาและความสำคัญของปัญหา"),
        P("ข้าวเป็นพืชเศรษฐกิจหลักของประเทศไทยและเป็นแหล่งรายได้สำคัญของเกษตรกรหลายล้านครัวเรือน อย่างไรก็ตาม ชาวนายังเผชิญปัญหาสำคัญหลายด้าน ได้แก่ การระบาดของโรคและศัตรูพืชที่ตรวจพบล่าช้า ความผันผวนของสภาพอากาศ และการขาดเครื่องมือช่วยตัดสินใจที่เข้าถึงง่ายในระดับแปลงนา"),
        P("การวินิจฉัยโรคข้าวในปัจจุบันต้องอาศัยผู้เชี่ยวชาญหรือเจ้าหน้าที่เกษตร ซึ่งมีจำนวนจำกัดและเข้าถึงได้ยากในพื้นที่ห่างไกล ทำให้เกษตรกรจัดการโรคล่าช้าและสูญเสียผลผลิตโดยไม่จำเป็น ขณะเดียวกัน ความก้าวหน้าของปัญญาประดิษฐ์ (AI) โดยเฉพาะการประมวลผลภาพบนอุปกรณ์ (on-device inference) เปิดโอกาสให้สร้างเครื่องมือวินิจฉัยที่ทำงานได้แม้ในพื้นที่สัญญาณอินเทอร์เน็ตจำกัด"),
        P([run("งานวิจัยนี้จึงพัฒนาแอปพลิเคชัน ", {}), run("“RiceSmart”", { bold: true, color: GREEN }), run(" ซึ่งรวมความสามารถด้านการตรวจโรค/ศัตรูพืชจากภาพถ่าย การพยากรณ์ผลผลิต และการพยากรณ์อากาศ ไว้ในแอปเดียว โดยออกแบบให้ใช้งานง่าย ทำงานบนอุปกรณ์เป็นหลัก และคำนึงถึงความเป็นส่วนตัวของผู้ใช้", {})]),

        H2("๑.๒ วัตถุประสงค์ของการวิจัย"),
        num("เพื่อพัฒนาแอปพลิเคชันบนมือถือที่ช่วยชาวนาตรวจหาโรคและศัตรูพืชของข้าวจากภาพถ่ายได้ด้วยตนเอง", "obj"),
        num("เพื่อพัฒนาแบบจำลองพยากรณ์ผลผลิตข้าวที่อธิบายได้ (explainable) โดยอ้างอิงปัจจัยด้านอากาศและสุขภาพพืช", "obj"),
        num("เพื่อบูรณาการข้อมูลพยากรณ์อากาศเชิงพื้นที่เข้ากับการตัดสินใจของเกษตรกร", "obj"),
        num("เพื่อออกแบบระบบที่รักษาความเป็นส่วนตัว โดยประมวลผลบนอุปกรณ์เป็นหลักและส่งข้อมูลออกนอกเครื่องเฉพาะเมื่อผู้ใช้ยินยอม", "obj"),

        H2("๑.๓ ขอบเขตของการวิจัย"),
        bullet("รองรับการตรวจโรคและศัตรูพืชของข้าวจากภาพถ่ายใบและต้นข้าว"),
        bullet("แบบจำลองพยากรณ์ผลผลิตเป็นแบบ baseline เชิงอธิบาย อิงสัมประสิทธิ์จากงานวิจัยข้าวไทย (ยังไม่ใช่โมเดลที่เทรนจากข้อมูลจริง)"),
        bullet("พัฒนาด้วย Flutter รองรับทั้ง iOS และ Android"),
        bullet("ใช้ภาษาไทยเป็นภาษาหลักของส่วนติดต่อผู้ใช้"),

        H2("๑.๔ ประโยชน์ที่คาดว่าจะได้รับ"),
        bullet("ชาวนาตรวจหาโรคข้าวได้รวดเร็วและจัดการได้ทันท่วงที ลดการสูญเสียผลผลิต"),
        bullet("ได้เครื่องมือประเมินผลผลิตล่วงหน้าเพื่อวางแผนการเพาะปลูกและการตลาด"),
        bullet("ลดการพึ่งพาผู้เชี่ยวชาญและการเดินทาง เข้าถึงเทคโนโลยีได้แม้ในพื้นที่ห่างไกล"),

        // ================= บทที่ 2 =================
        H1("บทที่ ๒  ทฤษฎีและงานที่เกี่ยวข้อง"),
        H2("๒.๑ การประมวลผลภาพบนอุปกรณ์ (On-device Inference)"),
        P("การรันโมเดลการเรียนรู้เชิงลึกบนตัวอุปกรณ์โดยตรงช่วยให้แอปทำงานได้แม้ไม่มีอินเทอร์เน็ต ตอบสนองเร็ว และรักษาความเป็นส่วนตัวเพราะภาพไม่ต้องถูกอัปโหลดขึ้นเซิร์ฟเวอร์ เหมาะกับบริบทการใช้งานในแปลงนาที่สัญญาณอาจไม่เสถียร"),
        H2("๒.๒ แบบจำลองภาษาเชิงภาพแบบหลายรูปแบบ (Multimodal Vision LLM)"),
        P("เมื่อผลการวินิจฉัยบนอุปกรณ์ไม่แน่ใจ ระบบเปิดทางเลือกให้ผู้ใช้ขอ “ความเห็นที่สอง” จากแบบจำลองภาษาเชิงภาพบนคลาวด์ เช่น Claude และ Gemini ซึ่งสามารถวิเคราะห์ภาพและให้คำอธิบายเชิงลึกพร้อมคำแนะนำการจัดการ"),
        H2("๒.๓ แบบจำลองพยากรณ์ผลผลิตเชิงสถิติ"),
        P("งานวิจัยด้านข้าวไทย (ศูนย์วิจัยข้าวปทุมธานี, 2561; IRRI, 2020) ชี้ว่าปัจจัยหลักที่กำหนดผลผลิต ได้แก่ ปริมาณความร้อนสะสม (Growing Degree Days: GDD) ปริมาณน้ำฝน และการระบาดของโรค/ศัตรูพืช งานวิจัยนี้นำความรู้ดังกล่าวมาสร้างแบบจำลองเชิงเส้นแบบอธิบายได้ ที่ผู้ใช้เข้าใจที่มาของตัวเลขได้"),
        H2("๒.๔ เทคโนโลยีที่ใช้พัฒนา"),
        makeTable([3120, 6240],
          ["เทคโนโลยี", "บทบาทในระบบ"],
          [
            ["Flutter / Dart", "พัฒนาแอปข้ามแพลตฟอร์ม (iOS / Android) ด้วยฐานโค้ดเดียว"],
            ["Riverpod", "การจัดการสถานะ (state management) แบบ reactive"],
            ["On-device ML", "ประมวลผลภาพตรวจโรค/ศัตรูพืชบนเครื่อง"],
            ["Claude / Gemini API", "ความเห็นที่สองจากแบบจำลองภาษาเชิงภาพ (opt-in)"],
            ["Weather API + GPS", "พยากรณ์อากาศเชิงพื้นที่และจับคู่จังหวัดอัตโนมัติ"],
          ]),

        // ================= บทที่ 3 =================
        H1("บทที่ ๓  การออกแบบและพัฒนาระบบ"),
        H2("๓.๑ สถาปัตยกรรมระบบโดยรวม"),
        P("RiceSmart ออกแบบเป็นสถาปัตยกรรมแบบแยกฟีเจอร์ (feature-first) ประกอบด้วย ๔ โมดูลหลักที่ทำงานร่วมกัน โดยมีโปรไฟล์ชาวนาเป็นศูนย์กลางเชื่อมข้อมูลตำแหน่ง ขนาดแปลง และการตั้งค่าต่าง ๆ"),
        makeTable([2600, 3200, 3560],
          ["โมดูล", "หน้าที่หลัก", "การทำงาน"],
          [
            ["ตรวจโรค/ศัตรูพืช", "วินิจฉัยจากภาพถ่าย", "บนอุปกรณ์ + ความเห็นที่สองคลาวด์"],
            ["พยากรณ์ผลผลิต", "ประเมินผลผลิตล่วงหน้า", "โมเดลเชิงอธิบายอิงงานวิจัย"],
            ["พยากรณ์อากาศ", "แสดงสภาพอากาศรายพื้นที่", "GPS / จังหวัด / ผู้ใช้ตั้งเอง"],
            ["โปรไฟล์ชาวนา", "เก็บข้อมูลผู้ใช้และแปลง", "ขนาดแปลง (ไร่), จังหวัด, LLM ที่เลือก"],
          ]),

        H2("๓.๒ โมดูลตรวจโรคและศัตรูพืช"),
        P("ผู้ใช้ถ่ายภาพใบหรือต้นข้าว ระบบจะประมวลผลบนอุปกรณ์และแสดงผลในรูปการ์ดผลลัพธ์ (Disease Result Card) พร้อมระดับความเชื่อมั่น (confidence) เป็นเปอร์เซ็นต์ หากผู้ใช้ต้องการความมั่นใจเพิ่ม สามารถกดปุ่ม "),
        P([run("“ถามผู้เชี่ยวชาญคลาวด์” ", { bold: true, color: GREEN }), run("เพื่อส่งภาพไปวิเคราะห์ด้วย Claude หรือ Gemini โดยภาพจะ", {}), run("ออกจากเครื่องเฉพาะเมื่อผู้ใช้กดยืนยันเท่านั้น", { bold: true }), run(" ซึ่งเป็นหัวใจของการออกแบบที่รักษาความเป็นส่วนตัว (privacy-preserving by default)", {})]),
        bullet("เส้นทางหลัก: ประมวลผลบนเครื่อง — เร็ว ออฟไลน์ได้ และเป็นส่วนตัว"),
        bullet("เส้นทางเสริม: ความเห็นที่สองจากคลาวด์ — เลือกผู้ให้บริการได้ (Claude / Gemini) และเป็นแบบ opt-in"),
        bullet("รองรับทั้งโรคพืช (disease) และศัตรูพืช (pest) แยกการวิเคราะห์"),

        H2("๓.๓ โมดูลพยากรณ์ผลผลิต"),
        P("แบบจำลองคำนวณผลผลิต (ตัน/ไร่) จากค่าฐานของจังหวัดแล้วปรับด้วยปัจจัยสำคัญ ๔ ด้าน ได้แก่ ความร้อนสะสม (GDD) การระบาดของโรค การระบาดของศัตรูพืช และปริมาณน้ำฝน จากนั้นจำกัดค่าให้อยู่ในช่วงที่สมเหตุสมผล และให้ระดับความเชื่อมั่นตามระยะการเจริญเติบโต"),
        P("ค่าอ้างอิงผลผลิต (ตัน/ไร่):", { bold: true, after: 60 }),
        makeTable([6240, 3120],
          ["สถานการณ์", "ผลผลิต (ตัน/ไร่)"],
          [
            ["ค่าเฉลี่ยข้าวไทย (เขตชลประทาน)", "~0.75"],
            ["การจัดการดี + อากาศเอื้ออำนวย", "~1.00"],
            ["มีความเครียด (โรค/แล้ง/น้ำท่วม)", "~0.50"],
          ]),
        P("ปัจจัยและน้ำหนักในแบบจำลอง:", { bold: true, after: 60, spacing: { before: 160 } }),
        makeTable([2600, 3760, 3000],
          ["ปัจจัย", "หลักการ", "ผลต่อผลผลิต"],
          [
            ["GDD (ความร้อนสะสม)", "เหมาะที่สุดราว 2,400 (ฐาน 10°C) ลักษณะระฆังคว่ำ", "ปรับในช่วง 0.70–1.00"],
            ["โรคพืช", "แต่ละครั้งที่พบลดผลผลิต ~4%", "สูงสุด −40%"],
            ["ศัตรูพืช", "แต่ละครั้งที่พบลดผลผลิต ~3%", "สูงสุด −30%"],
            ["น้ำฝน", "เหมาะ ~1,200–1,600 มม./ฤดู น้อย/มากเกินไปลดผลผลิต", "0.70–1.00"],
          ]),
        P("ระดับความเชื่อมั่นตามระยะการเจริญเติบโต:", { bold: true, after: 60, spacing: { before: 160 } }),
        makeTable([3000, 3360, 3000],
          ["ระยะการเจริญเติบโต", "ช่วงเวลา (วันหลังปักดำ)", "ความเชื่อมั่น"],
          [
            ["ระยะกล้า (Seedling)", "< 25", "40%"],
            ["ระยะแตกกอ (Tillering)", "25–54", "55%"],
            ["ระยะตั้งท้อง (Booting)", "55–74", "70%"],
            ["ระยะออกรวง (Heading)", "75–94", "82%"],
            ["ระยะน้ำนม (Grain Filling)", "95–114", "90%"],
            ["ระยะเก็บเกี่ยว (Maturity)", "≥ 115", "96%"],
          ]),
        P("จุดเด่นของแบบจำลองนี้คือ ทุกตัวเลขอธิบายที่มาได้ (explainable) เกษตรกรเห็นว่าผลผลิตที่พยากรณ์ลดลงเพราะปัจจัยใด เช่น พบโรคหลายครั้งหรือฝนมากเกินไป จึงนำไปสู่การตัดสินใจจัดการได้ตรงจุด", { spacing: { before: 160 } }),

        H2("๓.๔ โมดูลพยากรณ์อากาศ"),
        P("ระบบกำหนดตำแหน่งเพื่อดึงพยากรณ์อากาศตามลำดับความสำคัญ ๓ ขั้น เพื่อให้ได้ข้อมูลที่ถูกต้องและสะดวกต่อผู้ใช้"),
        num("ตำแหน่งที่ผู้ใช้บันทึกไว้ (SharedPreferences)"),
        num("ตำแหน่ง GPS ของอุปกรณ์ พร้อมจับคู่จังหวัดอัตโนมัติ"),
        num("หากไม่มีทั้งสองอย่าง ระบบจะเปิดให้ผู้ใช้เลือกพื้นที่เองผ่านตัวเลือกจังหวัด"),
        P("ข้อมูลอากาศยังถูกนำไปใช้เป็นอินพุตของแบบจำลองพยากรณ์ผลผลิต (เช่น ความร้อนสะสมและน้ำฝน) ทำให้ทั้งสองโมดูลทำงานเสริมกัน", { spacing: { before: 120 } }),

        H2("๓.๕ โมดูลโปรไฟล์ชาวนา"),
        P("โปรไฟล์เก็บข้อมูลพื้นฐานของเกษตรกร ได้แก่ ชื่อ จังหวัด พิกัดแปลง ขนาดแปลง (ไร่) แบบจำลองภาษาที่เลือกใช้ และภาษาของแอป ข้อมูลเหล่านี้เป็นศูนย์กลางที่โมดูลอื่นเรียกใช้ เช่น ขนาดแปลงใช้แปลงผลผลิตต่อไร่เป็นผลผลิตรวม และพิกัดใช้ดึงพยากรณ์อากาศ"),

        // ================= บทที่ 4 =================
        H1("บทที่ ๔  ผลการดำเนินงาน"),
        H2("๔.๑ ผลการพัฒนาระบบ"),
        P("ผลการพัฒนาได้แอปพลิเคชัน RiceSmart ที่ทำงานได้ครบ ๔ โมดูลตามที่ออกแบบ รองรับทั้ง iOS และ Android จากฐานโค้ดเดียว ส่วนติดต่อผู้ใช้เป็นภาษาไทยทั้งหมด"),
        bullet("ตรวจโรค/ศัตรูพืชจากภาพได้บนอุปกรณ์ พร้อมแสดงระดับความเชื่อมั่น"),
        bullet("ขอความเห็นที่สองจากคลาวด์ได้แบบ opt-in เลือกผู้ให้บริการได้"),
        bullet("พยากรณ์ผลผลิตพร้อมแยกแยะปัจจัยที่มีผล และฉายภาพแนวโน้มล่วงหน้า 6 สัปดาห์"),
        bullet("พยากรณ์อากาศรายพื้นที่ด้วย GPS และจับคู่จังหวัดอัตโนมัติ"),

        H2("๔.๒ จุดเด่นของระบบ"),
        makeTable([3120, 6240],
          ["จุดเด่น", "รายละเอียด"],
          [
            ["รักษาความเป็นส่วนตัว", "ประมวลผลบนเครื่องเป็นค่าเริ่มต้น ภาพออกนอกเครื่องเฉพาะเมื่อผู้ใช้ยินยอม"],
            ["ใช้งานออฟไลน์ได้", "ฟังก์ชันหลักทำงานได้แม้สัญญาณอินเทอร์เน็ตจำกัด"],
            ["อธิบายได้", "ผลพยากรณ์ผลผลิตแสดงที่มาของแต่ละปัจจัย"],
            ["เข้าถึงง่าย", "ภาษาไทย ออกแบบสำหรับเกษตรกรทั่วไป"],
            ["ยืดหยุ่น", "เลือกแบบจำลองภาษา (Claude / Gemini) ได้ตามต้องการ"],
          ]),

        // ================= บทที่ 5 =================
        H1("บทที่ ๕  สรุปและข้อเสนอแนะ"),
        H2("๕.๑ สรุปผลการวิจัย"),
        P("งานวิจัยนี้ประสบความสำเร็จในการพัฒนาแอปพลิเคชัน RiceSmart ที่รวมการตรวจโรค/ศัตรูพืช การพยากรณ์ผลผลิต และการพยากรณ์อากาศ ไว้ในแอปเดียว โดยยึดหลักการประมวลผลบนอุปกรณ์เป็นหลักเพื่อความเป็นส่วนตัวและการใช้งานออฟไลน์ พร้อมเปิดทางเลือกความเห็นที่สองจากคลาวด์เมื่อจำเป็น ระบบจึงตอบโจทย์การเข้าถึงเทคโนโลยีของเกษตรกรไทยได้จริง"),
        H2("๕.๒ ข้อจำกัด"),
        bullet("แบบจำลองพยากรณ์ผลผลิตเป็น baseline เชิงอธิบาย ยังไม่ได้เทรนจากข้อมูลผลผลิตจริง จึงควรปรับสัมประสิทธิ์ด้วยข้อมูลภาคสนามต่อไป"),
        bullet("ความแม่นยำของการตรวจโรคขึ้นอยู่กับคุณภาพภาพและชุดข้อมูลที่ใช้ฝึกโมเดล"),
        bullet("ความเห็นที่สองจากคลาวด์ต้องใช้อินเทอร์เน็ตและขึ้นกับบริการภายนอก"),
        H2("๕.๓ ข้อเสนอแนะและงานในอนาคต"),
        num("เก็บข้อมูลผลผลิตจริงเพื่อปรับ (calibrate) แบบจำลองด้วยการถดถอยจากข้อมูลจริง"),
        num("ขยายชนิดโรคและศัตรูพืชที่ตรวจจับได้ และปรับปรุงโมเดลบนอุปกรณ์ให้แม่นยำขึ้น"),
        num("เพิ่มระบบแจ้งเตือนเชิงรุกเมื่อสภาพอากาศเสี่ยงต่อการระบาดของโรค"),
        num("ทดสอบการใช้งานจริงกับกลุ่มเกษตรกรเพื่อประเมินผลด้านการยอมรับและประโยชน์"),

        // ================= ปิดท้าย =================
        new Paragraph({ pageBreakBefore: true, spacing: { before: 2000, after: 200 }, alignment: AlignmentType.CENTER,
          children: [new TextRun({ text: "ขอบคุณครับ/ค่ะ", bold: true, size: 56, color: DARKGREEN, font: FONT })] }),
        new Paragraph({ alignment: AlignmentType.CENTER,
          children: [new TextRun({ text: "ยินดีรับฟังคำถามและข้อเสนอแนะจากคณะกรรมการ", size: 32, color: GREY, font: FONT })] }),
      ],
    },
  ],
});

Packer.toBuffer(doc).then((buffer) => {
  fs.writeFileSync("RiceSmart_Presentation.docx", buffer);
  console.log("wrote RiceSmart_Presentation.docx");
});
