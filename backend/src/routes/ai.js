const express = require('express');
const rateLimit = require('express-rate-limit');
const authMiddleware = require('../middleware/auth');

const router = express.Router();

// Yêu cầu đăng nhập hợp lệ trước khi gọi AI Proxy
router.use(authMiddleware);

// Giới hạn tốc độ riêng theo userId: 20 req/phút/user
const aiUserLimiter = rateLimit({
  windowMs: 60 * 1000,
  max: 20,
  standardHeaders: true,
  legacyHeaders: false,
  keyGenerator: (req) => `ai_${req.userId}`,
  message: { error: 'Bạn đang gửi yêu cầu AI quá nhanh. Vui lòng thử lại sau ít giây.' },
});

router.use(aiUserLimiter);

function buildPersonaInstruction(persona, locale) {
  if (locale === 'en') {
    if (persona === 'strict_mom') {
      return 'Adopt the persona of a funny, loving but strict Asian Mom who scolds playfully when spending too much.';
    }
    if (persona === 'wise_advisor') {
      return 'Adopt the persona of a calm, analytical Wise Financial Advisor giving concise, sharp insights.';
    }
    return 'Adopt the persona of a warm, enthusiastic Supportive Cheerleader celebrating good tracking habits.';
  }

  if (persona === 'strict_mom') {
    return 'Nhập vai "Mẹ Hay Cằn Nhằn": hài hước, nghiêm khắc đáng yêu, hay xót tiền khi thấy tiêu xài hoang phí.';
  }
  if (persona === 'wise_advisor') {
    return 'Nhập vai "Người Cố Vấn Thông Thái": điềm tĩnh, phân tích số liệu ngắn gọn và chuyên nghiệp.';
  }
  return 'Nhập vai "Cổ Động Viên Ủng Hộ": ấm áp, vui vẻ, luôn khích lệ người dùng giữ thói quen tốt.';
}

function buildPrompt({ userInput, groups, wallets, locale, currentCurrency, persona }) {
  const safeGroups = Array.isArray(groups) ? groups.slice(0, 100) : [];
  const safeWallets = Array.isArray(wallets) ? wallets.slice(0, 50) : [];

  const groupsMapping = safeGroups
    .map((g) => `${g.id}: ${g.name} (${g.type})`)
    .join('\n');
  const walletsMapping = safeWallets
    .map((w) => `${w.id}: ${w.name}`)
    .join('\n');

  const nowIso = new Date().toISOString();
  const currency = currentCurrency === 'USD' ? 'USD' : 'VND';
  const personaGuide = buildPersonaInstruction(persona, locale);

  return `Bạn là trợ lý tài chính Mochi AI. ${personaGuide}
Người dùng sẽ nhập một câu tự nhiên (có thể chứa 1 HOẶC NHIỀU giao dịch, ví dụ: "bữa tối 100k, mua sắm 400k").
Hãy bóc tách và CHỈ trả về ĐÚNG 1 OBJECT JSON theo cấu trúc:
{
  "personaReply": "Câu trả lời ngắn 1-2 câu đúng tính cách được giao (${locale === 'en' ? 'bằng tiếng Anh' : 'bằng tiếng Việt'})",
  "items": [
    {
      "intent": "addTransaction" | "queryTransactions" | "createWallet",
      "amount": number (số tiền chính xác, KHÔNG tự nhân tỷ giá; vd 50k -> 50000, 1.5 USD -> 1.5),
      "currency": "USD" | "VND" (mặc định "${currency}"),
      "groupId": number (ID nhóm phù hợp nhất),
      "walletId": number (ID ví nếu được nhắc tên, ngược lại 0),
      "type": "expense" | "income",
      "note": "ghi chú ngắn gọn",
      "isRealTransaction": boolean,
      "date": "${nowIso}",
      "queryDateFrom": string | null,
      "queryDateTo": string | null,
      "walletName": string | null,
      "walletBalance": number
    }
  ]
}

Danh sách các nhóm (ID: Tên (Loại)):
${groupsMapping}

Danh sách các ví (ID: Tên):
${walletsMapping}

Câu nói người dùng: ${JSON.stringify(userInput)}`;
}

// POST /ai/parse-transaction
router.post('/parse-transaction', async (req, res) => {
  try {
    const rawKey = (process.env.GEMINI_API_KEY || '').replace(/['"]/g, '').trim();
    if (!rawKey) {
      return res.status(503).json({ error: 'AI_NOT_CONFIGURED' });
    }

    const { userInput, groups, wallets, locale, currentCurrency, persona } = req.body || {};
    if (!userInput || typeof userInput !== 'string' || userInput.trim().length === 0) {
      return res.status(400).json({ error: 'Dữ liệu đầu vào không hợp lệ' });
    }
    if (userInput.length > 1000) {
      return res.status(400).json({ error: 'Câu nhập quá dài (tối đa 1000 ký tự)' });
    }

    const prompt = buildPrompt({
      userInput: userInput.trim(),
      groups,
      wallets,
      locale,
      currentCurrency,
      persona,
    });

    const attempts = [
      { version: 'v1beta', model: 'gemini-2.5-flash' },
      { version: 'v1beta', model: 'gemini-2.0-flash' },
      { version: 'v1', model: 'gemini-2.0-flash' },
    ];

    for (const { version, model } of attempts) {
      const url = `https://generativelanguage.googleapis.com/${version}/models/${model}:generateContent?key=${encodeURIComponent(rawKey)}`;
      try {
        const response = await fetch(url, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            contents: [{ parts: [{ text: prompt }] }],
            generationConfig: { responseMimeType: 'application/json' },
          }),
          signal: AbortSignal.timeout(15000),
        });

        if (response.ok) {
          const jsonBody = await response.json();
          const text = jsonBody?.candidates?.[0]?.content?.parts?.[0]?.text;
          if (text) {
            const cleaned = text.replace(/```json/g, '').replace(/```/g, '').trim();
            const parsed = JSON.parse(cleaned);
            return res.json({ result: parsed });
          }
        }
      } catch (_) {
        // Thử model dự phòng tiếp theo
      }
    }

    return res.status(502).json({ error: 'Không thể kết nối dịch vụ AI lúc này' });
  } catch (err) {
    console.error('AI parse error:', err.message);
    return res.status(500).json({ error: 'Lỗi hệ thống' });
  }
});

// POST /ai/scan-receipt — Multimodal Vision OCR + QR Extraction cho cả Chrome Web & Mobile
router.post('/scan-receipt', async (req, res) => {
  try {
    const rawKey = (process.env.GEMINI_API_KEY || '').replace(/['"]/g, '').trim();
    if (!rawKey) {
      return res.status(503).json({ error: 'AI_NOT_CONFIGURED' });
    }

    const { imageBase64, mimeType } = req.body || {};
    if (!imageBase64 || typeof imageBase64 !== 'string' || imageBase64.length < 32) {
      return res.status(400).json({ error: 'Ảnh hóa đơn không hợp lệ' });
    }
    if (imageBase64.length > 5.5 * 1024 * 1024) {
      return res.status(413).json({ error: 'Ảnh hóa đơn quá lớn (tối đa ~4MB)' });
    }

    const safeMime = ['image/jpeg', 'image/png', 'image/webp'].includes(mimeType)
      ? mimeType
      : 'image/jpeg';

    const visionPrompt = `Bạn là hệ thống OCR và đọc mã QR hóa đơn chi tiêu tiếng Việt độ chính xác cao.
Hãy đọc toàn bộ văn bản biên lai VÀ mã QR (VietQR 000201..., QR hóa đơn điện tử GDT) nếu có trong ảnh.
CHỈ trả về ĐÚNG 1 JSON OBJECT theo cấu trúc sau, KHÔNG giải thích thêm:
{
  "totalAmount": number (tổng số tiền thanh toán quy đổi ra VND nguyên, ví dụ 125000; để 0 nếu không tìm thấy),
  "merchantName": string | null (tên cửa hàng, siêu thị, quán cafe hoặc đơn vị thụ hưởng),
  "transactionDate": string | null (định dạng YYYY-MM-DD nếu có trên hóa đơn),
  "invoiceCode": string | null (số hóa đơn / mã đơn hàng nếu có),
  "description": string | null (tóm tắt mặt hàng hoặc nội dung thanh toán ngắn gọn),
  "qrPayload": string | null (chuỗi dữ liệu thô của mã QR nếu đọc được),
  "rawText": string (toàn bộ nội dung chữ đọc được từ ảnh),
  "confidence": number (từ 0.0 đến 1.0)
}`;

    const attempts = [
      { version: 'v1beta', model: 'gemini-2.5-flash' },
      { version: 'v1beta', model: 'gemini-2.0-flash' },
      { version: 'v1', model: 'gemini-2.0-flash' },
    ];

    for (const { version, model } of attempts) {
      const url = `https://generativelanguage.googleapis.com/${version}/models/${model}:generateContent?key=${encodeURIComponent(rawKey)}`;
      try {
        const response = await fetch(url, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            contents: [
              {
                parts: [
                  { text: visionPrompt },
                  { inlineData: { mimeType: safeMime, data: imageBase64 } },
                ],
              },
            ],
            generationConfig: { responseMimeType: 'application/json' },
          }),
          signal: AbortSignal.timeout(20000),
        });

        if (response.ok) {
          const jsonBody = await response.json();
          const text = jsonBody?.candidates?.[0]?.content?.parts?.[0]?.text;
          if (text) {
            const cleaned = text.replace(/```json/g, '').replace(/```/g, '').trim();
            const parsed = JSON.parse(cleaned);
            return res.json({ result: parsed });
          }
        }
      } catch (_) {
        // Thử model dự phòng tiếp theo
      }
    }

    return res.status(502).json({ error: 'Không thể phân tích ảnh qua dịch vụ AI lúc này' });
  } catch (err) {
    console.error('AI scan-receipt error:', err.message);
    return res.status(500).json({ error: 'Lỗi hệ thống khi xử lý ảnh hóa đơn' });
  }
});

module.exports = router;
