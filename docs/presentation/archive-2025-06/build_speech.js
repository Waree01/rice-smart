const {
  Document, Packer, Paragraph, TextRun, Table, TableRow, TableCell,
  Header, Footer, AlignmentType, LevelFormat, HeadingLevel,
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

// Spoken script block (the words to say) — shaded box look via left border + bg
const say = (paras) =>
  new Table({
    width: { size: 9360, type: WidthType.DXA }, columnWidths: [9360],
    rows: [ new TableRow({ children: [ new TableCell({
      width: { size: 9360, type: WidthType.DXA },
      shading: { fill: LIGHT, type: ShadingType.CLEAR },
      borders: {
        top: { style: BorderStyle.NONE }, bottom: { style: BorderStyle.NONE }, right: { style: BorderStyle.NONE },
        left: { style: BorderStyle.SINGLE, size: 18, color: GREEN } },
      margins: { top: 120, bottom: 120, left: 200, right: 160 },
      children: paras.map((t) => new Paragraph({ spacing: { after: 100, line: 320 },
        children: [new TextRun({ text: "“" + t + "”", size: BODY, font: FONT })] })),
    }) ] }) ],
  });

const note = (text) => new Paragraph({ spacing: { before: 60, after: 160, line: 300 },
  children: [ new TextRun({ text: "📝 โน้ตผู้พูด: ", bold: true, size: 28, color: AMBER, font: FONT }),
              new TextRun({ text, size: 28, italics: true, color: GREY, font: FONT }) ] });

const slide = (title, time) => new Paragraph({ heading: HeadingLevel.HEADING_2, spacing: { before: 260, after: 100 },
  children: [ new TextRun({ text: title, bold: true, size: 32, color: GREEN, font: FONT }),
              new TextRun({ text: "   ⏱ " + time, size: 26, color: GREY, font: FONT }) ] });

const H1 = (text) => new Paragraph({ heading: HeadingLevel.HEADING_1, pageBreakBefore: true,
  children: [new TextRun({ text, bold: true, size: 40, color: DARKGREEN, font: FONT })] });

const P = (text, o = {}) => new Paragraph({ spacing: { after: o.after ?? 120, line: 300 },
  children: [new TextRun({ text, size: o.size ?? BODY, bold: o.bold, italics: o.italics, color: o.color, font: FONT })] });

const bullet = (text) => new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 70, line: 300 },
  children: [new TextRun({ text, size: BODY, font: FONT })] });

// Q&A helper
const qa = (q, a) => [
  new Paragraph({ spacing: { before: 120, after: 40, line: 300 },
    children: [ new TextRun({ text: "❓ ", size: 28 }), new TextRun({ text: "ถาม: ", bold: true, size: BODY, color: DARKGREEN, font: FONT }),
                new TextRun({ text: q, bold: true, size: BODY, font: FONT }) ] }),
  new Paragraph({ spacing: { after: 140, line: 300 },
    children: [ new TextRun({ text: "💬 ตอบ: ", bold: true, size: BODY, color: GREEN, font: FONT }),
                new TextRun({ text: a, size: BODY, font: FONT }) ] }),
];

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
        style: { paragraph: { indent: { left: 720, hanging: 360 } } } } ] } ] },
  sections: [{
    properties: { page: { size: { width: 12240, height: 15840 }, margin: { top: 1440, right: 1440, bottom: 1440, left: 1440 } } },
    headers: { default: new Header({ children: [new Paragraph({ alignment: AlignmentType.RIGHT,
      border: { bottom: { style: BorderStyle.SINGLE, size: 4, color: GREEN, space: 4 } },
      children: [new TextRun({ text: "RiceSmart — สคริปต์พูดนำเสนอ", size: 22, color: GREY, font: FONT })] })] }) },
    footers: { default: new Footer({ children: [new Paragraph({ alignment: AlignmentType.CENTER,
      children: [new TextRun({ text: "หน้า ", size: 22, color: GREY, font: FONT }),
                 new TextRun({ children: [PageNumber.CURRENT], size: 22, color: GREY, font: FONT })] })] }) },
    children: [
      new Paragraph({ spacing: { before: 100, after: 40 }, alignment: AlignmentType.CENTER,
        children: [new TextRun({ text: "🎤 สคริปต์พูดนำเสนอ", bold: true, size: 48, color: DARKGREEN, font: FONT })] }),
      new Paragraph({ spacing: { after: 40 }, alignment: AlignmentType.CENTER,
        children: [new TextRun({ text: "RiceSmart — แอปพลิเคชันผู้ช่วยอัจฉริยะสำหรับชาวนาไทย", bold: true, size: 32, color: GREEN, font: FONT })] }),
      new Paragraph({ spacing: { after: 200 }, alignment: AlignmentType.CENTER,
        children: [new TextRun({ text: "สำหรับการสอบป้องกันวิทยานิพนธ์ (เวลารวมประมาณ 13–15 นาที)", size: 28, italics: true, color: GREY, font: FONT })] }),

      P("วิธีใช้สคริปต์นี้:", { bold: true, color: AMBER, after: 60 }),
      bullet("ข้อความใน “เครื่องหมายคำพูด” คือสิ่งที่พูดได้เลย ปรับเป็นคำของตัวเองได้"),
      bullet("ตัวเลข ⏱ คือเวลาโดยประมาณของแต่ละช่วง รวมทั้งหมด ~13–15 นาที"),
      bullet("ส่วน “โน้ตผู้พูด” คือสิ่งที่ควรทำ/ชี้บนสไลด์ ไม่ต้องพูดออกมา"),
      bullet("ท้ายเล่มมีแนวคำถาม–คำตอบที่กรรมการมักถาม ควรซ้อมให้คล่อง"),

      // ====================== สคริปต์ ======================
      H1("ส่วนที่ ๑ — สคริปต์พูดตามสไลด์"),

      slide("สไลด์ ๑ : หน้าปก / แนะนำตัว", "30 วินาที"),
      say([
        "เรียนประธานและคณะกรรมการที่เคารพทุกท่านค่ะ ดิฉัน นางสาววริสรา แยมไสย นักศึกษาสาขาวิทยาการข้อมูลและนวัตกรรมซอฟต์แวร์ คณะวิทยาศาสตร์ มหาวิทยาลัยอุบลราชธานี",
        "วันนี้ดิฉันขอนำเสนอโครงงานเรื่อง RiceSmart แอปพลิเคชันผู้ช่วยอัจฉริยะสำหรับชาวนาไทย โดยมีอาจารย์ (ชื่ออาจารย์ที่ปรึกษา) เป็นอาจารย์ที่ปรึกษาค่ะ",
      ]),
      note("ยืนตรง สบตากรรมการ ยิ้ม พูดช้าและชัด อย่ารีบ ช่วงนี้คือช่วงสร้างความประทับใจแรก"),

      slide("สไลด์ ๒ : ที่มาและความสำคัญของปัญหา", "1.5 นาที"),
      say([
        "ข้าวเป็นพืชเศรษฐกิจหลักของประเทศไทยและเป็นรายได้สำคัญของชาวนาหลายล้านครัวเรือนค่ะ แต่ปัจจุบันชาวนายังเจอปัญหาสำคัญหลายอย่าง",
        "อย่างแรกคือ เวลาข้าวเป็นโรคหรือมีแมลงระบาด การวินิจฉัยต้องอาศัยผู้เชี่ยวชาญหรือเจ้าหน้าที่เกษตร ซึ่งมีจำนวนจำกัดและเข้าถึงยากในพื้นที่ห่างไกล ทำให้กว่าจะรู้ว่าเป็นโรคอะไรก็สายไปแล้ว ผลผลิตเสียหายโดยไม่จำเป็น",
        "อย่างที่สอง สภาพอากาศที่ผันผวนทำให้วางแผนการเพาะปลูกได้ยาก และชาวนาส่วนใหญ่ยังขาดเครื่องมือช่วยตัดสินใจที่ใช้งานง่ายถึงระดับแปลงนา",
        "ในขณะเดียวกัน เทคโนโลยีปัญญาประดิษฐ์ก็ก้าวหน้ามาก โดยเฉพาะการประมวลผลภาพบนมือถือ ที่ทำงานได้แม้สัญญาณอินเทอร์เน็ตไม่ดี ดิฉันจึงเห็นโอกาสที่จะนำ AI มาช่วยแก้ปัญหานี้ จึงเป็นที่มาของโครงงาน RiceSmart ค่ะ",
      ]),
      note("เน้นคำว่า ‘ตรวจช้า–ผลผลิตเสียหาย’ และ ‘เข้าถึงผู้เชี่ยวชาญยาก’ เพราะเป็นเหตุผลที่ทำให้โครงงานนี้จำเป็น"),

      slide("สไลด์ ๓ : วัตถุประสงค์", "1 นาที"),
      say([
        "โครงงานนี้มีวัตถุประสงค์หลัก 5 ข้อค่ะ",
        "หนึ่ง พัฒนาระบบช่วยบริหารจัดการการปลูกข้าวด้วย AI สอง ช่วยให้เกษตรกรตรวจจับโรคและแมลงได้อย่างรวดเร็ว สาม ช่วยวางแผนการเพาะปลูกได้อย่างมีประสิทธิภาพ สี่ ช่วยให้ตัดสินใจโดยอิงข้อมูลสภาพอากาศ และห้า ลดต้นทุนและเพิ่มผลผลิตให้เกษตรกรค่ะ",
      ]),
      note("ไม่ต้องอ่านทุกตัวอักษรบนสไลด์ พูดสรุปใจความ แล้วชี้ให้กรรมการอ่านเอง"),

      slide("สไลด์ ๔ : ภาพรวมระบบและฟังก์ชันหลัก", "2 นาที"),
      say([
        "RiceSmart ออกแบบเป็นแอปบนมือถือ ที่ทำงานบนเครื่องเป็นหลักเพื่อให้ใช้ได้แม้ไม่มีอินเทอร์เน็ต และรักษาความเป็นส่วนตัวค่ะ ฟังก์ชันหลักแบ่งได้ดังนี้",
        "ฟังก์ชันแรกและสำคัญที่สุดคือ การตรวจโรคและแมลงจากภาพถ่าย ชาวนาแค่ถ่ายรูปใบข้าว ระบบ AI ในเครื่องจะวิเคราะห์และบอกชื่อโรคพร้อมระดับความมั่นใจเป็นเปอร์เซ็นต์ จากนั้นแสดงคำแนะนำในการจัดการและรักษา",
        "ถ้าผลยังไม่ชัดเจน ผู้ใช้สามารถกดขอความเห็นที่สองจาก AI บนคลาวด์ได้ โดยรูปจะถูกส่งออกจากเครื่องเฉพาะเมื่อผู้ใช้กดยินยอมเท่านั้น ซึ่งเป็นหัวใจของการออกแบบที่ให้ความสำคัญกับความเป็นส่วนตัว",
        "นอกจากนี้ยังมีแชตบอทชื่อ ‘พัสดี’ ให้สอบถามเรื่องการปลูกข้าวได้ มีระบบดูพยากรณ์อากาศตามพื้นที่ และฟังก์ชันพยากรณ์ผลผลิต ที่ประเมินผลผลิตล่วงหน้าจากสภาพอากาศและจำนวนครั้งที่พบโรคค่ะ",
      ]),
      note("ถ้ามีสกรีนช็อตแอป ให้ชี้ประกอบ ช่วงนี้กรรมการอยากเห็นว่า ‘แอปทำงานจริง’"),

      slide("สไลด์ ๕ : จุดเด่นและฟังก์ชันนวัตกรรม (หัวใจการนำเสนอ)", "3 นาที"),
      say([
        "จุดที่ทำให้ RiceSmart แตกต่างจากแอปเกษตรทั่วไป คือดิฉันได้ยกระดับระบบจากการ ‘ตั้งรับรายคน’ ไปสู่การ ‘พยากรณ์เชิงรุกด้วยปัญญารวมหมู่’ ผ่านฟังก์ชันนวัตกรรม 3 อย่างค่ะ",
        "อย่างแรก คือ แผนที่เตือนภัยการระบาดเชิงพื้นที่ ทุกครั้งที่ผู้ใช้ตรวจพบโรค ระบบจะเก็บพิกัดแบบไม่ระบุตัวตน แล้วนำข้อมูลของทุกคนมารวมเป็นแผนที่ความร้อน แสดงว่าตอนนี้โรคกำลังระบาดที่ไหน และเตือนผู้ใช้ที่อยู่ในแนวเสี่ยงล่วงหน้า ตรงนี้ใช้เทคนิคการจัดกลุ่มเชิงพื้นที่ หรือ spatial clustering ค่ะ",
        "อย่างที่สอง คือ การพยากรณ์ความเสี่ยงโรคจากสภาพอากาศ เนื่องจากโรคข้าวหลายชนิด เช่น โรคไหม้ ระบาดเมื่ออากาศชื้นและอุณหภูมิเหมาะสม ระบบจึงนำพยากรณ์อากาศล่วงหน้ามาคำนวณเป็นดัชนีความเสี่ยง แล้วเตือนชาวนาให้ป้องกัน ‘ก่อน’ ที่โรคจะเกิด ไม่ใช่ตรวจหลังจากเป็นแล้ว",
        "และอย่างที่สาม คือ แถบเทียบสีใบดิจิทัล ชาวนาถ่ายรูปใบข้าว ระบบจะวิเคราะห์เฉดสีเขียวเทียบกับแถบมาตรฐานของ IRRI แล้วแนะนำปริมาณปุ๋ยไนโตรเจนที่เหมาะสม ช่วยลดต้นทุนปุ๋ยและเพิ่มผลผลิตได้จริง",
        "ทั้งสามฟังก์ชันนี้ล้วนใช้ทักษะด้านวิทยาการข้อมูล และต่อยอดจากข้อมูลที่ระบบมีอยู่แล้วค่ะ",
      ]),
      note("ช่วงนี้สำคัญที่สุด — พูดให้มั่นใจ เน้นคำว่า ‘เชิงรุก’ ‘ปัญญารวมหมู่’ ‘ป้องกันก่อนเกิด’ และชื่อเทคนิค data science ให้กรรมการได้ยินชัด"),

      slide("สไลด์ ๖ : เครื่องมือและเทคโนโลยีที่ใช้พัฒนา", "1.5 นาที"),
      say([
        "ในด้านการพัฒนา ดิฉันใช้ Flutter และภาษา Dart ในการสร้างแอป ซึ่งเขียนครั้งเดียวใช้ได้ทั้ง iOS และ Android ใช้ Riverpod จัดการสถานะของแอป และ GoRouter จัดการการนำทาง",
        "ส่วนด้าน AI ใช้ TensorFlow Lite สำหรับประมวลผลตรวจโรคบนเครื่อง และเชื่อมต่อกับโมเดลภาษาบนคลาวด์อย่าง Claude และ Gemini ผ่านระบบ Multi-LLM Gateway สำหรับแชตบอทและการขอความเห็นที่สอง",
        "การเก็บข้อมูลในเครื่องใช้ SQLite และ Hive เพื่อให้ทำงานออฟไลน์ได้ และใช้ Dio สำหรับการเชื่อมต่อกับ Weather API ค่ะ",
      ]),
      note("ไม่ต้องท่องทุกตัว เลือกพูดตัวเด่น ๆ ถ้ากรรมการสนใจตัวไหนเดี๋ยวเขาถามเอง"),

      slide("สไลด์ ๗ : ประโยชน์ที่คาดว่าจะได้รับ", "1 นาที"),
      say([
        "ประโยชน์ของโครงงานนี้ คือ ชาวนาสามารถตรวจหาโรคข้าวได้รวดเร็วและจัดการได้ทันท่วงที ช่วยลดการสูญเสียผลผลิต ได้เครื่องมือประเมินผลผลิตและความเสี่ยงล่วงหน้าเพื่อวางแผนการเพาะปลูก และที่สำคัญคือช่วยลดการพึ่งพาผู้เชี่ยวชาญ ทำให้เทคโนโลยีเข้าถึงเกษตรกรในพื้นที่ห่างไกลได้ค่ะ",
      ]),

      slide("สไลด์ ๘ : สรุปและปิดการนำเสนอ", "1 นาที"),
      say([
        "โดยสรุป RiceSmart เป็นแอปพลิเคชันที่รวมการตรวจโรค การพยากรณ์ผลผลิตและอากาศ ไว้ในแอปเดียว และยกระดับด้วยฟังก์ชันพยากรณ์เชิงรุก ทั้งแผนที่เตือนระบาด การพยากรณ์โรคจากอากาศ และการแนะนำปุ๋ยจากสีใบ ซึ่งช่วยให้ชาวนาตัดสินใจได้ดีขึ้น ลดต้นทุน และเพิ่มผลผลิตค่ะ",
        "ดิฉันขอจบการนำเสนอเพียงเท่านี้ ขอบพระคุณคณะกรรมการทุกท่านค่ะ และยินดีรับฟังคำถามและข้อเสนอแนะค่ะ",
      ]),
      note("พูดประโยคปิดให้ช้าและหนักแน่น ยิ้ม โค้งเล็กน้อย แล้วรอคำถามอย่างมั่นใจ"),

      // ====================== Q&A ======================
      H1("ส่วนที่ ๒ — แนวคำถามกรรมการ และคำตอบที่ควรเตรียม"),
      P("ซ้อมตอบคำถามเหล่านี้ให้คล่อง จะช่วยให้ผ่านช่วง Q&A ได้อย่างมั่นใจค่ะ", { italics: true, color: GREY }),

      ...qa("แอปนี้ต่างจากแอปตรวจโรคพืชที่มีอยู่แล้วอย่างไร?",
        "จุดต่างหลักคือ แอปทั่วไปเป็นการ ‘ตรวจหลังเป็นโรคแล้ว’ และเป็นรายบุคคล แต่ RiceSmart เพิ่มมิติ ‘เชิงรุก’ คือพยากรณ์ความเสี่ยงโรคจากอากาศเพื่อป้องกันก่อนเกิด และมิติ ‘ชุมชน’ คือรวมข้อมูลการตรวจพบของผู้ใช้ทุกคนเป็นแผนที่เตือนการระบาด ซึ่งเป็นการใช้ปัญญารวมหมู่ค่ะ"),
      ...qa("ความแม่นยำของการตรวจโรคเป็นอย่างไร และวัดอย่างไร?",
        "ระบบแสดงค่าความมั่นใจ (confidence) เป็นเปอร์เซ็นต์ในทุกผลลัพธ์ และถ้าผู้ใช้ไม่มั่นใจสามารถขอความเห็นที่สองจาก AI บนคลาวด์ได้ ส่วนการประเมินความแม่นยำของโมเดล ใช้การแบ่งข้อมูลทดสอบและวัดด้วยค่า accuracy (หากมีผลทดสอบจริง ให้ใส่ตัวเลขตรงนี้)ค่ะ"),
      ...qa("โมเดลพยากรณ์ผลผลิตน่าเชื่อถือแค่ไหน ในเมื่อยังไม่ได้เทรนจากข้อมูลจริง?",
        "ตอนนี้เป็นแบบจำลองพื้นฐานเชิงอธิบาย ที่ใช้สัมประสิทธิ์จากงานวิจัยข้าวไทยและ IRRI จุดเด่นคืออธิบายได้ว่าตัวเลขมาจากปัจจัยใด เช่น พบโรคกี่ครั้ง ฝนมากน้อยแค่ไหน และออกแบบให้ปรับเทียบ (calibrate) ด้วยข้อมูลผลผลิตจริงได้ในอนาคตค่ะ"),
      ...qa("เรื่องความเป็นส่วนตัวของข้อมูลผู้ใช้ จัดการอย่างไร?",
        "ระบบประมวลผลบนเครื่องเป็นหลัก ภาพจะออกจากเครื่องเฉพาะเมื่อผู้ใช้กดยินยอมขอความเห็นที่สองเท่านั้น และข้อมูลพิกัดที่ใช้ทำแผนที่ระบาดเป็นแบบไม่ระบุตัวตนค่ะ"),
      ...qa("แผนที่เตือนระบาดต้องมีผู้ใช้จำนวนมากถึงจะได้ผลไม่ใช่หรือ?",
        "ถูกต้องค่ะ ยิ่งมีผู้ใช้มากยิ่งแม่นยำ ในช่วงแรกจึงเสริมด้วยการพยากรณ์โรคจากอากาศ และการที่ผู้ดูแลประกาศการระบาดได้ เพื่อให้ระบบมีประโยชน์ตั้งแต่ผู้ใช้ยังไม่มาก แล้วค่อยแม่นยำขึ้นเมื่อชุมชนใหญ่ขึ้นค่ะ"),
      ...qa("ทำไมเลือกใช้ Flutter และประมวลผลบนเครื่อง?",
        "เพราะ Flutter เขียนครั้งเดียวรองรับทั้ง iOS และ Android ลดเวลาพัฒนา และการประมวลผลบนเครื่องด้วย TensorFlow Lite ทำให้แอปใช้งานได้แม้สัญญาณอินเทอร์เน็ตไม่ดีในพื้นที่นา ตอบสนองเร็ว และเป็นส่วนตัวค่ะ"),

      new Paragraph({ spacing: { before: 300 }, alignment: AlignmentType.CENTER,
        children: [new TextRun({ text: "— ขอให้สอบผ่านด้วยดีนะคะ สู้ ๆ ค่ะ —", size: 30, italics: true, color: GREEN, font: FONT })] }),
    ],
  }],
});

Packer.toBuffer(doc).then((buffer) => {
  fs.writeFileSync("RiceSmart_Speech.docx", buffer);
  console.log("wrote RiceSmart_Speech.docx");
});
