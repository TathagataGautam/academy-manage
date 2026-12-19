# तथागत PSC Academy — Management System (Phase 1)

manage.tathagatapsc.in पर चलेगा। Page GitHub से, data Supabase (project: tathagata-academy, Mumbai) में।
Phase 1: Login, Student, Teacher, Batch, Attendance, Fees (7 तारीख़ + ₹100 late fee), Active/Inactive, Trash/Restore, Undo/Redo, History, CSV download.
Phase 1.5: Library — seat map, member (बाहर के student भी), ₹500/महीना fees, किताबें, issue/return, overdue list।
Phase 1.6: Non-Teaching Staff — चपरासी/सफ़ाई/clerk/librarian/guard/driver, salary + advance का हिसाब। Salary सिर्फ़ Admin को दिखती है, Principal/teacher को नहीं।
Phase 1.7: Teaching + Non-Teaching attendance एक ही screen पर, एक ही Save से — हाज़िर/ग़ैरहाज़िर/छुट्टी/आधा दिन, महीने के हाज़िर दिन साथ में।
Phase 1.8: Principal और Admin अलग-अलग (यह Phase 1.9 से उलट गया है, नीचे देखो)।
Phase 1.9: **Admin सबसे ऊपर** — salary, settings, permanent delete, किसी का भी Undo, और बाकी सबको rights देना (Principal/Admin/Teacher/Staff) सिर्फ़ Admin। Principal रोज़ का बड़ा काम करता है। Attendance कोई भी login वाला ले सकता है।

## Setup — क्रम से (एक बार)

### 1. Database बनाओ (schema.sql)
1. supabase.com → project **tathagata-academy** खोलो
2. बाईं ओर **SQL Editor** → **New query**
3. `schema.sql` का पूरा content paste करो → **Run**
4. "Success" आए तो तालिकाएँ, नियम (RLS) सब बन गए।

### 2. अपना Admin login बनाओ (सबसे ऊपर वाला)
1. Supabase → **Authentication → Users → Add user → Create new user**
2. Email: अपना email, Password: मज़बूत password (note में रख लो, किसी को मत भेजो)
3. "Auto Confirm User" चालू रखो → Create
4. बने हुए user की **UID** copy करो
5. SQL Editor में यह चलाओ (UID और नाम बदलकर):
   ```sql
   insert into public.profiles (id, name, role)
   values ('यहाँ-UID-paste-करो', 'Tathagata', 'admin');
   ```

### 3. Teacher का login (जब teacher जोड़ना हो)
1. Authentication → Users → Add user (teacher का email + password, Auto Confirm चालू)
2. SQL Editor में:
   ```sql
   insert into public.profiles (id, name, role)
   values ('teacher-की-UID', 'Teacher का नाम', 'teacher');
   ```
3. App में ज़्यादा → Teacher → नया Teacher: वही नाम लिखो (नाम profile से मेल खाए तो login अपने आप जुड़ जाएगा), batch चुनो।
   Teacher सिर्फ़ अपने batch के student देखेगा, attendance लगाएगा, fees जमा करेगा।
   Inactive करने पर उसका login बंद हो जाएगा।

### 4. Website पर डालो (GitHub Pages + subdomain)
1. GitHub पर नया repo बनाओ, जैसे `academy-manage` (public चलेगा — data Supabase में login के पीछे है, page में कोई गुप्त चीज़ नहीं; publishable key public-safe है)
2. इस folder की `index.html` repo में डालो → Settings → Pages → Branch: main → Save
3. Pages में Custom domain: `manage.tathagatapsc.in` लिखो
4. Hostinger DNS में नया record: Type **CNAME**, Name **manage**, Target **tathagatagautam.github.io**
5. कुछ मिनट बाद https://manage.tathagatapsc.in खुलेगा। Pages में "Enforce HTTPS" चालू कर दो।

### 5. Library चालू करो (Phase 1.5)
1. Supabase → SQL Editor → `schema_library.sql` का पूरा content paste → **Run** (सिर्फ़ एक बार; पूरा `schema.sql` दोबारा मत चलाना)
2. App में नीचे **Library** tab खोलो → सबसे ऊपर **कुल seat कितनी हैं** भरो → setting save करो (fees ₹500 और समय सुबह 6 – रात 1 पहले से भरा है, बदल सकते हो)
3. Seat map में खाली (हरी) seat tap करके member जोड़ो, या "+ नया Member" से। Academy का student हो तो चुन लो, बाहर का हो तो खाली छोड़ दो।
4. किताबें जोड़ो, फिर "किताब दो / वापस लो" से issue करो — वापस की तारीख़ 14 दिन बाद अपने आप आती है, बदल सकते हो। देर वाली किताबें overdue list में लाल दिखेंगी।
5. Teacher library member/किताब देख सकता है, fees जमा और किताब issue/return कर सकता है; member/किताब जोड़ना Principal भी कर सकता है, हटाना और setting सिर्फ़ Admin।

### 6. Non-Teaching Staff चालू करो (Phase 1.6)
1. Supabase → SQL Editor → `schema_staff.sql` का पूरा content paste → **Run** (सिर्फ़ एक बार; पूरा `schema.sql` दोबारा मत चलाना)
2. App में **ज़्यादा → Non-Teaching Staff** → "+ नया Staff": नाम, पद (चपरासी/सफ़ाई/clerk/librarian/guard/driver — अपना पद भी लिख सकते हो), mobile, जुड़ने की तारीख़, महीने की salary।
3. **Salary सिर्फ़ Admin को दिखेगी** — salary अलग तालिका में है, Principal/teacher/staff login को staff की list दिखेगी पर salary और salary payment बिल्कुल नहीं।
4. रोज़ की attendance नीचे Phase 1.7 वाले combined screen से लगती है।
5. Salary/advance देते समय "Salary / Advance दो" से entry करो — receipt number अपने आप बनेगा, advance इस महीने की salary से घटकर बाकी रकम दिखेगी।
6. Clerk/Librarian को login देना हो तो teacher जैसा ही: Authentication में user बनाओ, फिर SQL Editor में role `'staff'` रखकर profile बनाओ —
   ```sql
   insert into public.profiles (id, name, role)
   values ('staff-की-UID', 'Staff का नाम', 'staff');
   ```
   फिर app में staff जोड़ते/बदलते समय वही नाम और login email लिखो, login जुड़ जाएगा। Staff login library fees/किताब issue-return और staff attendance कर पाएगा; student/fees में उसका हाथ नहीं होगा। Inactive करने पर login बंद।

## रोज़ का काम
- **Attendance:** नीचे Attendance → batch → तारीख़ → हाज़िर/ग़ैरहाज़िर/छुट्टी → Save
- **Fees:** नीचे Fees → student → रकम → Save, receipt number अपने आप बनेगा (TPA-2026-001)
- **ग़लती हो जाए:** नीचे "हो गया · Undo" पट्टी आएगी; पुराना काम ज़्यादा → History से Undo/Redo (30 दिन तक)
- **Student गया:** हटाओ मत, **Inactive** करो — list से हट जाएगा, हिसाब सुरक्षित रहेगा
- **Backup:** महीने में एक बार ज़्यादा → Settings से तीनों CSV download करके phone में रख लो

## ध्यान रहे
- **service_role key कभी किसी को मत दो** — app में सिर्फ़ publishable key है, असली सुरक्षा login + RLS नियमों से है।
- Database password भूल जाओ तो Supabase Settings → Database से reset हो जाता है।
- Free project एक हफ़्ता बिल्कुल इस्तेमाल न हो तो सो जाता है — रोज़ इस्तेमाल से नहीं सोएगा; सो जाए तो Supabase dashboard से एक click में जाग जाता है, data नहीं मिटता।
- Internet चाहिए — net न हो तो entry बाद में डालनी होगी।

### 7. Teaching + Non-Teaching attendance एक साथ (Phase 1.7)
1. Supabase → SQL Editor → `schema_teacher_attendance.sql` का पूरा content paste → **Run** (सिर्फ़ एक बार; पूरा `schema.sql` दोबारा मत चलाना)
2. App में **ज़्यादा** tab सबसे ऊपर **Staff Attendance — Teaching + Non-Teaching** card है: तारीख़ चुनो, ऊपर Teacher, नीचे non-teaching staff — हाज़िर/ग़ैरहाज़िर/छुट्टी/**आधा दिन** tap करो, **एक ही Save** से दोनों save होंगे।
3. हर नाम के नीचे इस महीने के हाज़िर दिन दिखते हैं (आधा दिन = 0.5)। Dashboard पर आज teacher+staff हाज़िर गिनती भी दिखती है।
4. Attendance **कोई भी login वाला** लगा सकता है — Admin, Principal, Teacher या Staff। ग़लती हो तो Undo से दोनों एक साथ वापस होंगे।

### 8. Principal / Admin अलग-अलग (Phase 1.8) — अब उलट गया है
यह हिस्सा Phase 1.9 से बदल गया है: पहले Principal ऊपर था, अब **Admin सबसे ऊपर** है। पुराना `schema_principal.sql` चल चुका हो तो भी कोई बात नहीं, Phase 1.9 वाला migration उसे ठीक कर देगा।

### 9. Admin सबसे ऊपर, rights Admin देगा (Phase 1.9)
1. Supabase → SQL Editor → `schema_admin_super.sql` का पूरा content paste → **Run** (सिर्फ़ एक बार; पूरा `schema.sql` दोबारा मत चलाना)
2. **अपने आप को Admin बनाओ** — यह न किया तो salary/settings/user management दिखना बंद हो जाएगा, क्योंकि Principal के पास वह rights नहीं हैं:
   ```sql
   update public.profiles set role = 'admin' where name = 'Tathagata';
   ```
3. किसी को right देना हो तो app में **ज़्यादा → 👑 User / Rights** (सिर्फ़ Admin को दिखता है): नाम के सामने role चुनो — Principal / Admin / Teacher / Staff — Active/Inactive करो, Save। ग़लती हो तो Undo से वापस होगा, History में भी दिखेगा।
4. **नया login यहाँ से नहीं बनता** — email/password वाला नया user Supabase **Authentication → Users → Add user** में बनता है, फिर SQL Editor में उसकी UID से profile बनाओ (role कुछ भी रख दो, बाद में app से बदल दोगे):
   ```sql
   insert into public.profiles (id, name, role)
   values ('नए-user-की-UID', 'नाम', 'teacher');
   ```
   उसके बाद app के User / Rights से उसे सही role दे दो। किसी को Admin बनाते समय app पहले पक्का पूछेगा, क्योंकि Admin सबसे ऊपर होता है।
5. अपना role/active तुम खुद app से नहीं बदल पाओगे — यह जान-बूझकर है, ताकि तुम खुद lock न हो जाओ।

| काम | Admin (सबसे ऊपर) | Principal | Teacher | Staff |
|---|---|---|---|---|
| Student/Teacher/Staff/Batch जोड़ना-बदलना, Active/Inactive | ✅ | ✅ | — | — |
| Fees जमा, Library member/किताब, किताब issue/return | ✅ | ✅ | अपने batch की fees, library fees/issue | library fees/issue |
| Attendance (student + teacher + staff) | ✅ | ✅ | ✅ | ✅ |
| Salary देखना/देना, advance | ✅ | — | — | — |
| Settings (library seat/fees, fees नियम), CSV download | ✅ | — | — | — |
| Rights देना — role बदलना, login Active/Inactive | ✅ किसी को भी | — (सिर्फ़ teacher/staff login बंद/चालू) | — | — |
| हटाओ (Trash) / Restore / permanent delete | ✅ | — (सिर्फ़ Inactive) | — | — |
| Undo/Redo | किसी का भी | सिर्फ़ अपना | सिर्फ़ अपना | सिर्फ़ अपना |

### 10. Password भूल गए? (Forgot Password)
- Login screen पर **"Password भूल गए?"** link है। Email डालने पर password बदलने का link उस email पर जाता है; link खोलने पर नया password बनाने का screen आता है।
- **सबके शुरू के password Admin ही तय करेगा** — नया login Supabase Authentication में बनाते समय Admin password रखकर उस व्यक्ति को देगा। बाद में कोई भूल जाए तो वह खुद reset link से बदल सकता है।
- ध्यान रहे: Supabase के free default email से reset link जाता है, पर उसकी **limit है — घंटे में कुछ ही email** जाते हैं, और कभी-कभी email spam/junk में भी चला जाता है। Link न पहुँचे या देर हो तो घबराना नहीं: **Admin Supabase → Authentication → Users** में जाकर उस user का password खुद बदल सकता है।
- Reset link **https://manage.tathagatapsc.in/** पर वापस आता है — Supabase → Authentication → URL Configuration में यह पता Site URL / Redirect URLs में होना चाहिए, वरना link काम नहीं करेगा।

## Student import (16 Dec 2026, 59 student)
1. Supabase SQL Editor me `schema_students_extra.sql` Run karo.
2. Phir `import_students.sql` chalao — file badi hai, isliye 4 hisso me baanti hai (batch wala hissa + Hissa 1/4 se 4/4). Ek-ek hissa paste karke Run kar sakte ho, ya poori file ek saath.
3. Dobara chalane par admission_no se duplicate nahi hoga.

### 11. Hisab — Session + Income + Expense (16 Dec 2026)
1. Supabase → SQL Editor → `schema_hisab.sql` का पूरा content paste → **Run** (सिर्फ़ एक बार; पूरा `schema.sql` दोबारा मत चलाना)। पहला current session (April–March, जैसे 2026-27) अपने आप बन जाएगा।
2. App में **ज़्यादा → 🧾 हिसाब — Income / Expense** सबसे ऊपर है (सिर्फ़ Admin + Principal को दिखता है; Teacher/Staff को बिल्कुल नहीं)।
3. **Income:** Fees और Library fees की income अपने आप जुड़ती है (जमा की तारीख़ के महीने में)। Admission/पुरानी fees/और आमदनी **Income जोड़ो** से details के साथ डालो — fees/library वाली income दोबारा manual मत डालो, दोहरी गिनती होगी।
4. **Expense जोड़ो:** तारीख़, category (rent/salary/electricity/internet/printing/other या अपना लिखा), रकम, किसे दिया, तरीका, note। **Expense देखो** में महीने + category से छाँटो, खोजो; category-wise total ऊपर दिखता है।
5. **Permanent ख़र्चा:** kiraya/bijli/internet जैसा हर महीने का ख़र्चा एक बार लिखो (नाम, रकम, महीने की तारीख़ 1–28)। हर महीने **"इस महीने के permanent ख़र्चे जोड़ो"** एक tap — सबकी entry बन जाएगी, दोबारा tap पर duplicate नहीं होगा। बंद किया हुआ ख़र्चा आगे नहीं जुड़ेगा।
6. **Salary का ख़र्चा सिर्फ़ Admin को:** staff salary/advance अपने आप ख़र्चे में जुड़ता है, सिर्फ़ Admin की screen पर। Salary category का expense/permanent ख़र्चा भी सिर्फ़ Admin जोड़/देख सकता है; Principal बाकी हिसाब देख और जोड़ सकता है, पर salary नहीं।
7. **सार:** चुने महीने की income, ख़र्चा, **बचत** ऊपर दिखती है; नीचे **साल का हिसाब** महीने-wise table + पूरे साल का total।
8. **New Session (सिर्फ़ Admin):** हिसाब card के नीचे नाम + शुरू/ख़त्म तारीख़ देकर नया session शुरू करो — पुराना बंद हो जाएगा, उसका हिसाब वैसा ही रहेगा, नई entry नए session में जाएगी। ऊपर Session चुनकर किसी भी session का हिसाब देख सकते हो। Student promote/batch बदलना session शुरू करते समय का अगला हिस्सा है (plan 12.8 में लिखा है)।
9. ग़लती हो तो हर entry पर Undo/History; हटाना सिर्फ़ Admin। Income/Expense CSV Settings से download होता है।

### 12. Professional UI + Hindi/English + Attendance rights (16 Dec 2026)
1. Supabase → SQL Editor → `schema_attendance_rights.sql` का पूरा content paste → **Run** (सिर्फ़ एक बार; पूरा `schema.sql` दोबारा मत चलाना)।
2. **दिखावट:** Desktop पर बाईं ओर साफ़ sidebar menu, mobile पर नीचे buttons। Dashboard पर बड़े number card (student, teacher, इस महीने fees आई, fees बाकी), fees collection (6 महीने) और student attendance (7 दिन) के chart, और हाल की activity।
3. **भाषा:** ऊपर **हिंदी / English** button — पूरी screen तुरंत बदलती है, page reload नहीं होता। **Default English** है; जो भाषा चुनोगे वह phone/browser में याद रहेगी।
4. **Student attendance एक page से:** Attendance tab में सारे batch section-wise एक साथ — तारीख़ चुनो, हर batch में "सब हाज़िर" tap करके ग़ैरहाज़िर/छुट्टी बदलो, **एक ही Save**। जिस batch की हाज़िरी लग चुकी वह हरा और "लग चुकी ✓" दिखेगा।
5. **Batch-wise right:** **ज़्यादा → 👑 User / Rights** (सिर्फ़ Admin) में Teacher/Staff के नीचे batch tick करो, Save। जिस batch का tick है सिर्फ़ वही उसे दिखेगा और वही की attendance वह लगा सकेगा — screen पर भी और database (RLS) में भी। एक teacher को कई batch दे सकते हो। Admin और Principal को सब batch अपने आप मिलते हैं। पुराने teacher-batch link से right अपने आप बन जाएँगे (migration seed करता है)।
6. **Staff attendance सिर्फ़ Admin/Principal:** Teacher/non-teaching staff की हाज़िरी अब सिर्फ़ Admin और Principal लगाएँगे — कोई अपनी खुद की हाज़िरी नहीं बदल सकता। Teacher/Staff login को वह card दिखेगा ही नहीं।
7. Migration न चला हो तो app टूटेगा नहीं: Admin/Principal को सब batch दिखेंगे, Teacher/Staff को attendance page पर साफ़ notice आएगा कि migration बाकी है, और User/Rights में batch tick बंद (disabled) रहेंगे।

### 13. Search-select + Fees pre-fill + Defaulters + Receipt (16 Dec 2026)
1. Supabase → SQL Editor → `schema_fees_prefill.sql` का पूरा content paste → **Run** (सिर्फ़ एक बार; पूरा `schema.sql` दोबारा मत चलाना)। इससे `batches.monthly_fee` column बनेगा और पुरानी fees से भर जाएगा। Migration न चला हो तो भी app चलेगा — batch fees पुराने `fee_amount` में save होगी और वहीं से pre-fill होगा।
2. **नाम खोजकर चुनो:** जहाँ भी student/member/book/staff चुनना है (Fees, Library member, Library fees, किताब issue, Salary), वहाँ अब dropdown नहीं है — **नाम के 3 अक्षर लिखते ही नामों की list आएगी**, tap करके चुनो। Admission No./mobile से भी खोज सकते हो। Attendance में ऊपर student खोजने का box है, Student list में **batch से छाँटने** का option जुड़ा है।
3. **Batch की महीने की fees:** ज़्यादा → Batch → बदलो → **महीने की fees (₹)** भरो। Import हुए batch में fees 0 है, इसलिए हर batch की fees एक बार भरनी होगी — तभी pre-fill आएगा। Fees screen पर student चुनते ही हिसाब दिखेगा: batch fees − छूट = तय रकम, 7 तारीख़ के बाद ₹100 late fee जुड़कर **कुल** अपने आप जमा रकम में भर जाएगा। रकम हाथ से बदल भी सकते हो। उस महीने की fees पहले से जमा हो तो वह भी दिखेगा।
4. **Defaulters:** Fees tab में महीना चुनकर बाकी वालों की list — हर नाम के सामने **जमा करो** button (seedha fees screen पर वह student भरा मिलेगा) और **WhatsApp / SMS reminder** button (parent के number पर तैयार message)। Dashboard की बाकी list में भी यही button हैं।
5. **Receipt:** Fees/Library fees save होते ही receipt बनेगी — **print** करो, **share** करो (phone का share menu), या सीधे parent के **WhatsApp** पर भेजो। हाल की जमा list में हर entry पर Receipt button है, पुरानी receipt फिर से print/share हो सकेगी।
6. **Dashboard shortcut:** Dashboard पर Fees जमा करो / Attendance लगाओ / नया Student / Library के बड़े button हैं।

### 14. eSkooly se aage — Fee Heads, Previous Balance, Salary Slip, Widgets, ID Card (16 Dec 2026)
1. Supabase → SQL Editor → `schema_eskooly_gaps.sql` का पूरा content paste → **Run** (सिर्फ़ एक बार; पूरा `schema.sql` दोबारा मत चलाना)। Migration न चला हो तो app टूटेगा नहीं — Fee Heads screen पर notice आएगा, heads जमा करते समय हाथ से भर सकते हो, छुट्टी का कारण/bonus-कटौती screen पर रहेंगे पर save नहीं होंगे।
2. **Fee Heads (Particulars):** Fees tab के नीचे **Fee Heads तय करो** card (Admin/Principal) — Admission, Registration, Books, Notes, Test Series, Fine, Other की रकम **सब batch** के लिए या किसी **एक batch** के लिए तय करो (batch वाली रकम सब-batch वाली पर भारी पड़ेगी)। Fees जमा करते समय student चुनते ही heads **pre-filled** आएँगे, वहाँ रकम बदल सकते हो; जो head इस महीने नहीं लेना उसे **0** कर दो। Total अपने आप बदलता रहेगा और receipt पर heads अलग-अलग छपेंगे।
3. **Previous Balance:** पिछले महीने का बाकी fees form में अपने आप दिखेगा और total में जुड़ेगा (पिछली entry के हिसाब से; कोई पुरानी entry न हो तो 0 — import हुए student पर अंदाज़ा लगाकर बड़ा बाकी नहीं दिखेगा)। Payment mode Cash/UPI/Bank पहले से है।
4. **Defaulters में partial भी:** जिसने आधी fees दी है वह भी बाकी list में **"आंशिक जमा"** निशान के साथ आएगा (eSkooly में नहीं आता)। हर नाम पर **"बाकी आगे ले जाओ"** button — अगले महीने की fees screen खुलेगी और बाकी Previous Balance में जुड़ा मिलेगा।
5. **Attendance:** सब student पहले से **Present (P)** चुने रहते हैं — सिर्फ़ ग़ैरहाज़िर (**A**) / छुट्टी (**L**) वाले को tap करो, button बड़े हैं। जिस batch की attendance नहीं लगी वहाँ **"अभी नहीं लगी"** badge दिखेगा। **L** दबाने पर छुट्टी का कारण लिखने का खाना खुलेगा (चाहो तो लिखो, ज़रूरी नहीं)। Staff attendance में भी P/A/L/H button हैं।
6. **Salary Slip + Salary Sheet:** Salary देते समय रकम salary/बाकी से pre-filled आएगी, **Bonus** और **कटौती** भरने पर **Net** अपने आप दिखेगा। Save होते ही **Salary Slip** बनेगी — print/share; हाल की list में हर entry पर Slip button है। नीचे **महीने की Salary Sheet** — सब staff की salary/bonus/कटौती/advance/दी/बाकी एक साथ, print भी होती है। (सिर्फ़ Admin)
7. **Dashboard widgets:** आज ग़ैरहाज़िर student की list, आज हाज़िर teacher/staff के नाम, इस महीने fees का **अंदाज़ा / जमा / बाकी सही %** के साथ (आधी जमा भी सही गिनी जाती है, पिछला बाकी अंदाज़े में जुड़ा है), batch-wise student **लड़के/लड़कियाँ**, और **जन्मदिन आज/कल**।
8. **Admission Letter + ID Card:** नया student save करते ही Admission Letter बनेगा — print/share/WhatsApp। Student list में हर नाम पर **ID Card** और **Admission Letter** button हैं; ID card पर नाम, batch, Admission No., mobile और photo की जगह है (photo बाद में लगेगी)।

### 15. Advance Fees + Active/Inactive screen + Pro Features (16 Dec 2026)
1. Supabase → SQL Editor → `schema_pro_features.sql` का पूरा content paste → **Run** (सिर्फ़ एक बार; पूरा `schema.sql` दोबारा मत चलाना)। Migration न चला हो तो app टूटेगा नहीं — Pro cards पर notice आएगा, advance fees फिर भी महीने-wise entry बनेगी।
2. **Advance fees:** Fees tab में **Fees का प्रकार → Advance (आगे के महीने)** चुनो, कितने महीने (1–12) लिखो — रकम अपने आप उतने महीने की भर जाएगी। **साल भर की fees एक साथ** देने पर छूट का खाना भी है, रकम घटकर आएगी। Entry हर महीने की अलग बनेगी (एक group में जुड़ी), इसलिए defaulter list और हिसाब सही रहेगा — जिस महीने की fees advance आ गई, वह महीना बाकी में नहीं आएगा। Receipt पर advance महीने और छूट दिखेगी।
3. **Active / Inactive अलग screen:** Student/Teacher/Staff की list में अब Inactive/Delete button नहीं हैं — वहाँ सिर्फ़ Active दिखते हैं। **ज़्यादा → 🔘 Active / Inactive** screen से ही Inactive करना, वापस Active करना और Delete (Trash) होगा, हर बार पहले पूछकर। Teacher/Staff Inactive करने पर उनका login भी बंद होगा। Trash से Restore भी वहीं से होगा (सिर्फ़ Admin)।
4. **Alumni:** उसी screen के नीचे Alumni हिस्सा है — पढ़ाई पूरी करके गए student को **"Alumni बनाओ"** दबाओ, record सुरक्षित रहेगा, fees/attendance list में नहीं आएगा। चाहो तो वापस Active भी कर सकते हो।
5. **Admission Enquiry (ज़्यादा tab):** नाम, mobile, batch, follow-up तारीख़, स्थिति (नई / बात हो गई / Academy आए / Admission हो गया / मन नहीं है)। Follow-up बीत गया हो तो निशान दिखेगा। हर enquiry पर WhatsApp/Call button और **"Admission करो"** — student बन जाएगा और enquiry अपने आप "Admission हो गया" हो जाएगी।
6. **Leave (छुट्टी):** Teacher/Staff अपनी छुट्टी माँगें (कब से–कब तक, कारण), Admin/Principal **मंज़ूर/नामंज़ूर** करें। Teacher/Staff को सिर्फ़ अपनी अर्ज़ी दिखेगी।
7. **Payroll Heads (सिर्फ़ Admin):** HRA, PF, यात्रा भत्ता जैसे Allowance/Deduction head एक बार तय करो। Salary देते समय head tick करते ही Bonus/कटौती अपने आप भर जाएगी।
8. **Notice / Event:** शीर्षक, विवरण, तारीख़, किसके लिए — सब login वालों को दिखेगा, लगाना Admin/Principal का काम है।
9. **Visitor Register:** visitor का नाम, mobile, काम, किससे मिलना है, आने/जाने का समय। "गया (Out)" button से जाने का समय एक tap में लगेगा।
10. **Inventory / Stock:** किताबें, copy, register जैसी चीज़ें — **Stock In** आया, **Stock Out** गया, बचा stock अपने आप सही रहेगा (database trigger से)। Stock कम हो तो चेतावनी का निशान दिखेगा। Enquiry/Visitor/Stock CSV Settings से download होता है।

### 16. Admin add kare, Teacher/Staff password khud banaye + Photo (16 Dec 2026)
1. Supabase → SQL Editor → `schema_signup_photo.sql` का पूरा content paste → **Run** (सिर्फ़ एक बार; पूरा `schema.sql` दोबारा मत चलाना)। Migration न चला हो तो app टूटेगा नहीं — photo पर notice आएगा, पर **email से जोड़ने के लिए यह Run करना ज़रूरी है**।
2. **असली entry Admin की है:** पहले तुम Teacher/Staff को **email के साथ add** करो, batch भी तुम ही tick करो — वही असली entry है। फिर teacher login screen पर **"Teacher/Staff? नया account बनाओ"** दबाकर **उसी email से अपना password खुद** बनाएगा। System email मिलाकर उसे उसी teacher record से जोड़ देगा, profile Active हो जाएगा और **तुम्हारे tick किए batch के attendance rights** उसे मिल जाएँगे। तुम्हें किसी का password बनाने/देने की ज़रूरत नहीं, और दोबारा approval भी नहीं देना है — तुम्हारा add करना ही approval है।
3. **जिस email को तुमने add नहीं किया:** उसका account बन भी जाए तो **कोई access नहीं** मिलेगा — login पर "Admin ने आपको add नहीं किया है" दिखेगा। वह **ज़्यादा → 👑 User / Rights** की list में सबसे ऊपर **Pending** दिखेगा (email समेत)। चाहो तो **"Add करके जोड़ो"** दबाओ — teacher/staff form नाम/email भरा खुलेगा, batch tick करके Save करते ही वह जुड़ जाएगा और login चालू हो जाएगा। न चाहो तो **"हटा दो"** — account rejected हो जाएगा, अंदर नहीं आएगा। कोई खुद को Admin/Principal या Active नहीं कर सकता — database (trigger + RLS) यही रोकता है।
4. **Supabase setting:** Authentication → Providers → Email में **"Allow new users to sign up"** चालू होना चाहिए। "Confirm email" चालू रखो तो teacher को पहले email पर आया link खोलना होगा; बंद रखो तो account बनते ही जुड़ जाएगा। Admin ने signup के **बाद** add किया हो तो भी teacher को दोबारा account नहीं बनाना — अगली बार login करते ही email match होकर जुड़ जाएगा।
5. **Photo:** Student/Teacher/Staff के form में **Photo** चुनो — photo phone/browser में ही **20–30 KB या उससे कम** (max 300px JPEG) होकर Supabase Storage के private `photos` bucket में जाएगी। Photo profile, list, Active/Inactive screen और **ID Card** पर दिखेगी; photo न हो तो नाम के initials वाला गोला दिखेगा। **Photo हटाओ** button से हट जाएगी। Photo सिर्फ़ login वाले देख सकते हैं (signed URL), upload सिर्फ़ Admin/Principal कर सकते हैं। हज़ार photo भी करीब 25 MB ही लेंगी — free storage में आराम से आएगा।
6. Teacher form में batch अब **एक-एक साफ़ row** में हैं — checkbox बाईं ओर, batch का नाम उसके बगल में; tick करने पर row हरी हो जाती है।

### 17. Staff Plus — Teacher/Staff jaankari, practical Salary, Library rights, Joining Letter (16 Dec 2026)
1. Supabase → SQL Editor → `schema_staff_plus.sql` का पूरा content paste → **Run** (सिर्फ़ एक बार; पूरा `schema.sql` दोबारा मत चलाना)। Migration न चला हो तो app टूटेगा नहीं — नए हिस्सों पर notice आएगा, non-teaching staff की पुरानी salary और library का पुराना काम चलता रहेगा।
2. **Teaching और Non-Teaching अलग-अलग साफ़:** Teacher form और Staff form दोनों में qualification, experience, जन्म तारीख़, लिंग, पता, जुड़ने की तारीख़ और Full time / Part time भर सकते हो। Profile में भी यही जानकारी दिखेगी। **Salary, Aadhaar/ID नंबर, bank/UPI और emergency contact सिर्फ़ Admin को दिखेगा** — Principal, Teacher, Staff किसी को नहीं (database RLS से भी बंद है)।
3. **Salary अब Teacher की भी:** ज़्यादा → Staff → Salary में नाम खोजो — Teaching और Non-Teaching दोनों आएँगे, नाम के नीचे प्रकार लिखा रहेगा। रकम बची हुई base salary से pre-filled आएगी, **partial payment** भी हो सकता है (बाकी अगली बार अपने आप आएगा)। Payment mode Cash/UPI/Bank है।
4. **Attendance से सुझाव, ज़बरदस्ती नहीं:** Salary देते समय उस महीने की हाज़िर/ग़ैरहाज़िर/छुट्टी/आधा दिन दिखेगा और ग़ैरहाज़िरी की कटौती का **सुझाव** अपने आप भरेगा (एक दिन की salary के हिसाब से)। Admin उसे बदल सकता है या **0** कर सकता है। मंज़ूर छुट्टी पर कटौती नहीं गिनी जाएगी। Allowance/Deduction heads tick करने से Bonus/कटौती भरेगी और slip पर head के नाम के साथ छपेगी।
5. **Advance / Loan ledger:** प्रकार **Advance** चुनकर रकम दो और **हर महीने कितना कटेगा** तय करो। अगली salary देते समय बाकी advance और कटौती का सुझाव अपने आप आएगा (बदल सकते हो)। किसको कितना advance बाकी है, यह salary list, salary sheet और slip — तीनों पर दिखेगा।
6. **Salary Sheet + बाकी list:** महीने की sheet में सब teacher/staff एक साथ — salary, bonus, कटौती, advance कटौती, दी, बाकी, advance बाकी और कुल। इस महीने जिनकी salary बाकी है उनकी list ऊपर रहेगी, **Salary दो** button से सीधे उसी की salary screen खुलेगी। Sheet print भी होती है।
7. **Salary Slip:** slip पर महीने की base salary, इस बार की रकम, heads, ग़ैरहाज़िरी/advance कटौती, advance बाकी और Net — सब छपेगा। Print/Share के साथ **WhatsApp और SMS** से सीधे teacher/staff के mobile पर भेज सकते हो। हाल की list से पुरानी slip फिर खुल जाएगी।
8. **Library teacher के rights:** ज़्यादा → 👑 User / Rights में हर Teacher/Staff के नीचे दो tick हैं — **📚 Library manage** (member, seat, किताबें, issue/return, library fees collect) और **✅ Library attendance**। Student attendance ऊपर batch tick से मिलेगी। Tick वाला teacher सिर्फ़ वही देखेगा — fees, हिसाब, salary उसे नहीं दिखेगा, और database (RLS) भी यही रोकेगा। Admin/Principal को सब अपने आप मिलता है। Library की setting (कुल seat/fees/समय) बदलना सिर्फ़ Admin का काम रहेगा।
9. **Library Attendance:** Library tab में नई screen — तारीख़ चुनो, सब member पहले से हाज़िर (P), सिर्फ़ ग़ैरहाज़िर (A)/छुट्टी (L) tap करो, एक Save। यह screen सिर्फ़ Admin/Principal और Library attendance tick वाले teacher को दिखेगी।
10. **Joining / Appointment Letter:** नया Teacher/Staff save करते ही joining letter अपने आप बनेगा — नाम, पद, batch (teacher का), जुड़ने की तारीख़, Full/Part time और **Terms & Conditions** के साथ। Salary letter पर दिखेगी, पर **Salary छिपाओ** button से हटा सकते हो (Principal के letter में salary आएगी ही नहीं)। Letter अपनी screen पर खुलेगा — **Print / Share / WhatsApp / SMS** से सीधे भेज दो। List और profile में भी **Joining Letter** button है। Terms बदलने हों तो ज़्यादा → Settings → **Joining Letter Terms** में एक line में एक term लिखकर Save कर दो — save रहेगा, हर नया letter उन्हीं terms से बनेगा।

### 18. Academy Logo — ek baar upload, hamesha wahi (16 Dec 2026)
1. Supabase → SQL Editor → `schema_logo.sql` का पूरा content paste → **Run** (सिर्फ़ एक बार; `schema_staff_plus.sql` के बाद)। Migration न चला हो तो app टूटेगा नहीं — Admin/Principal को upload वाला logo दिखेगा, Teacher/Staff को तय (embedded) logo, और Settings में notice आएगा।
2. **Logo लगाना:** ज़्यादा → Settings → **🖼️ Academy Logo** में logo की photo चुनो — अपने आप छोटी (max 400px, 60KB के अंदर) हो जाएगी, preview दिखेगा — फिर **Logo Save करो**। बस, एक ही बार।
3. **फिर हमेशा वही logo:** ऊपर header में, login screen पर, ID card, admission/joining letter, fees receipt, salary slip और उनकी **image** — सब में वही logo लगेगा, Teacher/Staff के login पर भी।
4. **बदलना / हटाना:** नया logo चुनकर Save कर दो तो पुराना बदल जाएगा। **Logo हटाओ** दबाओ तो upload वाला हट जाएगा और तय (पुराना) logo लगेगा। Logo सिर्फ़ Admin बदल सकता है।

### 19. Student Gap — beech me band, phir wapas (16 Dec 2026)
1. Supabase → SQL Editor → `schema_student_gap.sql` का पूरा content paste → **Run** (सिर्फ़ एक बार)। Migration न चला हो तो app टूटेगा नहीं — Inactive/Active पुराने तरीके से होगा और notice आएगा, पर बीच की fees हाथ से देखनी होगी।
2. **Admission date कभी नहीं बदलेगी** — वह असली date वैसी ही रहेगी। बीच में band रहने का समय अलग **gap record** में रहेगा, इसलिए हिसाब साफ़ रहेगा।
3. **Inactive करते समय** (ज़्यादा → Active / Inactive): एक छोटी screen खुलेगी — **किस date से band** और चाहो तो **वजह** लिखो। उसी date से fees और attendance बंद।
4. **वापस Active करते समय:** **किस date से फिर शुरू** लिखो। Screen पर पहले ही दिख जाएगा — कितने दिन band रहा, किस महीने कितनी fees लगेगी। **आधे महीने की fees** का तरीका तुम चुनोगे: **दिन के हिसाब से** (सुझाव — जितने दिन आया उतनी fees), **आधा महीना भी पूरा माफ़**, या **आधे महीने की भी पूरी fees**।
5. **Fees का नियम:** जिस महीने **पूरा band** रहा, उस महीने की fees **हमेशा 0** — तरीका कुछ भी चुना हो। Defaulter list में gap वाला महीना नहीं आएगा, late fee भी नहीं लगेगा। Fees जमा करते समय gap वाले महीने की रकम अपने आप घटकर आएगी (Advance fees में भी हर महीना अलग गिना जाएगा)। उदाहरण: fees ₹1,500, 10 जनवरी से 31 जनवरी band (21 दिन) — जनवरी में 10 दिन आया, तो दिन के हिसाब से fees करीब ₹484।
6. **Attendance:** gap के दिन student attendance list में नहीं आएगा और **absent नहीं गिना जाएगा** — profile की attendance गिनती में भी नहीं।
7. **Profile में:** student के नाम पर click करो — Admission तारीख़, **फिर शुरू होने की date** और पूरी **gap history** (कब से कब तक, कितने दिन, वजह, fees का तरीका) दिखेगी। तरीका बाद में बदलना हो तो वहीं से बदल दो; ग़लती से बना gap record वहीं से **हटाओ** भी सकते हो (सिर्फ़ Admin/Principal)। Alumni बनने पर भी gap record बनता है, ताकि वह कभी वापस आए तो बीच की fees न लगे।

### 20. Student Batch Change — batch badalna (16 Dec 2026)
1. Supabase → SQL Editor → `schema_batch_change.sql` का पूरा content paste → **Run** (सिर्फ़ एक बार)। Migration न चला हो तो app टूटेगा नहीं — सिर्फ़ batch बदलेगा और notice आएगा, पर history और fees का महीना हाथ से देखना होगा।
2. **Batch बदलना:** Student list या student के profile में **Batch बदलो** button है (Admin/Principal के लिए)। Screen खुलेगी — **नया batch** चुनो, **किस date से** नया batch, और **नए batch की fees कब से** लगेगी यह तुम चुनोगे: **उसी महीने से** या **अगले महीने से**। Save से पहले preview दिखेगा — attendance कब से नए batch में लगेगी और किस महीने कितनी fees लगेगी। चाहो तो वजह भी लिख सकते हो।
3. **पुराना record पुराने batch में:** उस date से पहले की attendance और जमा fees पुराने batch में ही रहेंगी — कुछ नहीं बदलेगा। नई attendance नए batch में लगेगी। पुरानी date की attendance खोलोगे तो student पुराने batch में ही दिखेगा।
4. **Fees का नियम:** जिस महीने से तुमने कहा, उसी महीने से नए batch की fees लगेगी; उससे पहले के महीने पुराने batch की fees के हिसाब से गिने जाएँगे — fees जमा करते समय, Advance fees में, defaulter list और profile में, सब जगह अपने आप। उदाहरण: 20 दिसंबर को ₹1,000 वाले batch से ₹1,500 वाले batch में गया और fees **अगले महीने से** चुना — दिसंबर की fees ₹1,000, जनवरी से ₹1,500। Student की **अपनी तय fees** हो तो batch बदलने से fees नहीं बदलेगी।
5. **History:** profile में **Batch बदलने की history** दिखेगी — कब, कहाँ से कहाँ, नए batch की fees किस महीने से, वजह। ग़लती से record बन गया हो तो वहीं से **हटाओ** सकते हो; सबसे नया record हटाओगे तो student पुराने batch पर वापस आ जाएगा। Undo/Redo भी चलेगा।
6. Student के **बदलो (Edit)** form से batch नहीं बदलेगा — वहाँ से कोशिश करोगे तो **Batch बदलो** button की ओर भेजेगा, ताकि date और fees का महीना हमेशा record रहे।

### 21. Test/Exam Marks + Fees Report + Batch Timetable (16 Dec 2026)
1. Supabase → SQL Editor → `schema_marks_report_timetable.sql` का पूरा content paste → **Run** (सिर्फ़ एक बार; पूरा `schema.sql` दोबारा मत चलाना)। Migration न चला हो तो app टूटेगा नहीं — Test/Timetable screen पर notice आएगा और test/marks/class save नहीं होंगे। **Fees Report के लिए कोई migration नहीं चाहिए** — वह मौजूदा fees/library data से बनती है।
2. **Test बनाना:** ज़्यादा → **Test / Exam → नया Test बनाओ** (Student tab के menu में भी है)। Test का नाम, batch, तारीख़ और **subject के साथ उनके पूरे नंबर (MM)** लिखो — एक subject भी चलेगा, ज़्यादा भी (**+ Subject जोड़ो**)। Save करते ही marks भरने की screen खुल जाएगी।
3. **Marks भरना:** हर student की एक line — subject-wise नंबर भरो, जो नहीं आया उसके आगे **Absent** tick कर दो। **कुल नंबर अपने आप** जुड़ेंगे। एक ही **सबके Marks Save करो** से सब save होगा। MM से ज़्यादा नंबर लिखोगे तो system रोकेगा और बताएगा किसके नंबर ग़लत हैं। खाली छोड़ा student result में नहीं आएगा; पहले भरे marks खाली करके Save करोगे तो वह result हट जाएगा।
4. **Result:** test की list में **Result देखो** — Rank के हिसाब से list, हर student के subject-wise नंबर, कुल, **प्रतिशत** और **Rank** (बराबर नंबर वालों की Rank एक ही, जैसे 1, 1, 3)। Absent वाले नीचे अलग दिखेंगे।
5. **Result Card:** हर student के आगे **Result Card** button — logo वाला card बनेगा, **image share (WhatsApp)**, print, और parent के number पर सीधा **WhatsApp/SMS text** भी जाएगा। Student के **profile में Test history** भी दिखेगी — हर test का result और वहीं से Result Card।
6. **Teacher के rights:** Teacher सिर्फ़ **अपने batch** (जिस batch का tick Admin ने User / Rights में दिया है) का test बना सकता है और उसी के marks भर सकता है। Admin/Principal सब batch का कर सकते हैं। Database (RLS) भी यही रोकता है — दूसरा batch का test teacher को दिखेगा ही नहीं।
7. **Fees Report:** Fees tab → **Fees Report**। **महीने की** या **पूरे साल की** चुनो, चाहो तो एक batch की भी। दिखेगा — **कुल आना चाहिए था** (Active student की तय fees, छूट और gap घटाकर, + उससे पहले का बाकी), **जमा हुई** (% के साथ), **बाकी रकम**, **छूट**, **late fee**, **Fee Heads जमा**, advance की छूट, **batch-wise हिसाब**, **chart** (साल की report में महीना-wise जमा, महीने की में batch-wise जमा) और **library fees** अलग से (आना चाहिए था / जमा / बाकी)। **Report print / share करो** से logo वाली image (chart समेत) और text share होगा।
8. **Timetable:** ज़्यादा → Academy → **Timetable**। **+ Class जोड़ो** — batch, **दिन**, शुरू/ख़त्म समय, subject और teacher चुनो। दिन के हिसाब से (सोमवार से रविवार) पूरी list दिखेगी। Set करना सिर्फ़ Admin/Principal का काम है।
9. **आज की class:** Dashboard के menu में **आज → आज की class** और Timetable screen के ऊपर भी — आज की सारी class समय के हिसाब से। **Teacher को सिर्फ़ अपनी class दिखेगी** (जिसमें उसका नाम है), Admin/Principal को सब।

### 22. Student/Parent Portal + Sibling/Family + Online UPI Fees (16 Dec 2026)
1. Supabase → SQL Editor → `schema_portal_family_payment.sql` का पूरा content paste → **Run** (सिर्फ़ एक बार; पूरा `schema.sql` दोबारा मत चलाना)। Migration न चला हो तो app टूटेगा नहीं — Family/Online payment/Settings UPI पर notice आएगा और student का बाकी record save होता रहेगा, पर portal login और family fees के लिए यह Run करना ज़रूरी है।
2. **Student/Parent login — असली entry Admin की है:** Student के **बदलो (Edit)** form में **Portal email** भरो (parent या student का email)। फिर parent/student login screen पर **"Teacher/Staff/Student/Parent? नया account बनाओ"** दबाकर **उसी email से अपना password खुद** बनाएगा और **Student / Parent** चुनेगा। System email मिलाकर उसे उसी student record से जोड़ देगा। जिस email को Admin ने add नहीं किया, उसका **कोई access नहीं** होगा — वह User / Rights में **Pending** दिखेगा; वहाँ **Add करके जोड़ो** दबाने से student form नाम/portal email भरा खुलेगा।
3. **Portal में सिर्फ़ अपना profile:** Student/Parent को admin वाले tab नहीं दिखेंगे — सिर्फ़ portal खुलेगा: **मेरा Profile, Attendance %, Fees due/receipt, Test Result, Timetable, Notice, Library Seat** और **Online Fees भरो**। एक समय एक ही screen खुलेगी। Database (RLS) से भी किसी और student का data नहीं मिलेगा — fees, attendance, marks, library, सब सिर्फ़ अपने (और अपनी family के भाई-बहन के) record तक सीमित है। Portal में **Rank नहीं दिखेगा**, क्योंकि दूसरे student के marks portal को मिलते ही नहीं — ग़लत rank दिखाने से अच्छा है न दिखाना।
4. **भाई-बहन / Family जोड़ना:** Student के profile में **भाई-बहन / Family जोड़ो** button है (Admin/Principal)। भाई-बहन का नाम खोजकर चुनो — दोनों एक family में जुड़ जाएँगे। Profile में family के सब बच्चे, हर एक का बाकी और **Family का कुल बाकी** दिखेगा। ग़लती हो तो वहीं से **Family से हटाओ** भी है। भाई-बहन हों तो **एक ही parent portal email** सब बच्चों पर डाल सकते हो — parent एक login से सब बच्चों को अलग-अलग चुनकर देखेगा, हर बच्चे का profile/fees/receipt अलग रहेगा।
5. **Family fees एक साथ, हिस्सा अलग-अलग:** Fees tab → **Family Fees — भाई-बहन एक साथ**। Family खोजकर चुनो — हर भाई-बहन का तय fees, पिछला बाकी, जमा, late fee और **बाकी** दिखेगा, हर एक का **हिस्सा** पहले से भरा आएगा (बदल भी सकते हो, partial भी चलेगा)। एक ही Save से **एक payment** जमा होगा, पर **हर student के हिस्से की अलग entry** बनेगी — इसलिए **एक साथ fees paid हो तो भी हर एक के personal profile और receipt में उसका अपना हिस्सा साफ़ दिखेगा** ("Family payment के साथ जमा · अपना हिस्सा" लिखा आएगा)। Save होते ही **combined receipt** बनेगी — family का कुल जमा/बाकी और हर बच्चे का हिस्सा अलग-अलग — print/share/**image (WhatsApp)**/WhatsApp/SMS सब चलेगा।
6. **Online fees — पहले UPI भरो:** ज़्यादा → Settings → **📱 Online Fees — Academy UPI** में academy की **UPI ID** और UPI पर दिखने वाला नाम भरकर Save करो (सिर्फ़ Admin)। UPI ID खाली रखोगे तो online payment बंद रहेगा और portal में साफ़ लिखा आएगा।
7. **Parent कैसे pay करेगा:** Portal → **Online Fees भरो** — हर बच्चे का हिस्सा और कुल रकम दिखेगी, **QR** और **UPI से payment करो** button आएगा (UPI ID copy भी कर सकता है)। Payment के बाद parent **UTR / Transaction ID** भरकर **"Payment किया — UTR भेजो"** दबाएगा। एक UTR दो बार नहीं भेजा जा सकेगा।
8. **Admin confirm — auto-confirm नहीं है:** यह payment gateway नहीं है, इसलिए **पैसा अपने आप confirm नहीं होता** — portal और Admin screen, दोनों पर यह साफ़ लिखा है। Parent के UTR भेजने पर Fees tab → **Online Payment Confirm** में pending list आएगी (किसकी fees, कितनी रकम, हर बच्चे का हिस्सा, UTR, payer का नाम/mobile)। पहले **अपने bank/UPI app में पैसा और UTR मिलाओ**, फिर **Confirm करो** दबाओ — तभी **हर student के हिस्से की अलग fees entry** बनेगी और receipt खुलेगी, जिसे **WhatsApp/SMS/image** से parent को भेज सकते हो। पैसा न आया हो तो **Reject करो** — parent को portal में दिखेगा कि payment reject हुआ, वह UTR जाँचकर फिर भेज सकेगा। Confirm होने तक fees entry नहीं बनती, इसलिए ग़लत/झूठा UTR fees में नहीं जुड़ेगा।
9. **Rights:** Student/Parent role को batch/library rights नहीं मिलते — User / Rights में उसके नीचे जुड़े student के नाम दिखेंगे, tick नहीं। Role student से बदलने/करने पर पहले पूछा जाएगा, क्योंकि उससे portal बंद हो सकता है। Portal login बंद करना हो तो User / Rights में उस user को Inactive कर दो — student का record और fees का हिसाब वैसा ही रहेगा।

### 23. Fees Expected महीना-wise + Admission Letter Terms (17 Dec 2026)
1. Supabase → SQL Editor → `schema_admission_terms.sql` का पूरा content paste → **Run** (सिर्फ़ एक बार; पूरा `schema.sql` दोबारा मत चलाना)। Migration न चला हो तो app टूटेगा नहीं — admission letter default terms से बनेगा, सिर्फ़ terms बदलकर save नहीं होंगे। **Fees expected के लिए कोई migration नहीं चाहिए** — वह मौजूदा admission/inactive/gap/batch-change record से बनता है।
2. **पुराने महीने का expected नहीं बदलेगा:** हर महीने का "कुल आना चाहिए था" उसी महीने के student से बनेगा। उदाहरण: October में 11 student थे और expected ₹15,000 था, जमा भी ₹15,000 हुआ तो collection **100%** रहेगा। November में 11 और आ गए तो November का expected ₹30,000 होगा — October का ₹15,000 ही रहेगा, सब महीने एक जैसे नहीं होंगे। यह नियम **Fees Report (महीना/साल), Dashboard estimation, defaulter list और previous balance** — सब जगह एक जैसा लगेगा।
3. **बीच महीने में आया या गया = दिन के हिसाब से:** admission date fees का पहला दिन है (16 October को admission, October 31 दिन का — fees 16/31 दिन की)। Inactive/Alumni की date से band माना जाएगा, उससे पहले के दिन की fees लगेगी (16 October से band — fees 15/31 दिन की)। पूरे महीने की fees नहीं लगेगी। Gap का चुना तरीका (दिन के हिसाब से / माफ़ / पूरी fees) पहले जैसा रहेगा, और batch बदलने पर fees का महीना भी पहले जैसा (उसी महीने से या अगले महीने से, जैसा चुना था)।
4. **Previous balance भी उसी हिसाब से:** पिछले महीने entry बनी हो तो उसका बाकी, बीच के महीने entry ही न बनी हो तो उस महीने की दिन-हिसाब वाली fees भी बाकी में जुड़ेगी। System में fees entry शुरू होने से पहले के महीने का अंदाज़ा नहीं लगेगा, इसलिए import हुए student पर पुराना बड़ा बाकी अपने आप नहीं दिखेगा। छोड़े हुए student का पुराना बाकी defaulter list में दिखेगा और fees जमा करने में उसका नाम (Inactive लिखा आएगा) चुनकर जमा भी होगा।
5. **Admission letter में fees + Terms:** letter में **Batch की महीने की fees − छूट = महीने की fees (देना है)** साफ़ दिखेगा (student की अपनी तय fees हो तो वही; batch fees set न हो तो "academy में तय करके बता दी जाएगी" लिखा आएगा, ग़लत रकम नहीं)। नीचे **Terms & Conditions** numbered list में आएँगे — image, print, share, WhatsApp/SMS, सब में।
6. **Terms बदलना:** ज़्यादा → Settings → **📄 Admission Letter — Terms & Conditions** में एक line में एक term लिखकर **Admission Terms Save करो** (सिर्फ़ Admin)। Admission letter से **Terms बदलो** button भी सीधा वहीं ले जाएगा। Save किए terms हर नए admission letter में आएँगे।
7. **ध्यान रहे:** हिसाब admission date और inactive/alumni date से बनता है, इसलिए ये date सही भरी हों। Inactive student की band date record न हो तो वह किसी महीने के expected में नहीं गिना जाएगा — date भरते ही हिसाब सही हो जाएगा। Admission date खाली हो तो student शुरू से माना जाएगा।

### 24. SIM से Auto SMS + Parent Slip Link + Android App (17 Dec 2026)
1. Supabase → SQL Editor → `schema_sms_parent_link.sql` का पूरा content paste → **Run** (सिर्फ़ एक बार; पूरा `schema.sql` दोबारा मत चलाना)। Migration न चला हो तो app टूटेगा नहीं — SMS screen पर notice दिखेगा, SMS नहीं जाएगा।
2. **App install करो:** `Tathagata-PSC-Academy-Manage.apk` phone में install करो (Play Store नहीं, सीधा APK; install के समय "unknown app" की अनुमति देनी पड़ सकती है)। App खुलते ही **SMS permission** माँगेगा — **Allow** करो, तभी SMS SIM से अपने आप जाएगा। App वही website है (manage.tathagatapsc.in), login वही Admin वाला।
3. **SMS कब जाता है:** नया **admission** (student/library member), **fees जमा** (पूरी/partial, family एक साथ, online confirm), **library fees जमा** — अपने आप। **Reminder** button से: Fees बाकी list में हर student के सामने **📩 SMS reminder**, ऊपर **सबको SMS reminder भेजो**; library fees बाकी में भी वही। एक ही दिन एक student को reminder दो बार नहीं जाएगा।
4. **SMS format (standard, छोटा):** student का नाम, महीना, जमा/बाकी रकम, Details link, Regards — इससे ज़्यादा कोई line नहीं। जैसे:
   `Rahul Kumar की October 2026 fees ₹1,500 जमा हो गई है। / Details: https://manage.tathagatapsc.in/?p=... / Regards: तथागत PSC Academy`
   Partial/reminder में बाकी रकम साफ़ लिखी आएगी। Library वाले में Regards: **तथागत लाइब्रेरी**।
5. **Details link:** बिना login खुलता है, parent को **सिर्फ़ अपने बच्चे** की fees slip, इस महीने जमा/बाकी और attendance दिखती है (family SMS में सब भाई-बहन, library में library slip)। Link का token अंदाज़ा नहीं लगाया जा सकता, database में सिर्फ़ उसका hash रहता है। हर link की **expiry** होती है (default 180 दिन) और ज़्यादा → **SMS / Parent Link** में हर link **बंद** भी कर सकते हो।
6. **Website पर fees जमा किया तो:** SMS pending list में रहेगा — **app खोलते ही SIM से अपने आप चला जाएगा**, या website से ही **📩 SMS भेजो** one-tap से भेजकर **भेज दिया** mark कर दो। App में fees जमा किया तो SMS उसी समय SIM से जाएगा। SMS गया/नहीं गया, सब **हाल के SMS** में दिखेगा; नहीं गया हो तो **फिर भेजो** है।
7. **Setting:** ज़्यादा → **SMS / Parent Link** — Auto SMS चालू/बंद, इस phone के SIM से भेजना है या नहीं (app में), parent link कितने दिन चले। यह setting उसी phone/browser में रहती है।
8. **ध्यान रहे:** SMS तुम्हारे SIM से जाता है, इसलिए SIM के plan में SMS होना चाहिए (recharge/gateway का अलग ख़र्चा नहीं)। Student/member का **mobile number** भरा होना चाहिए — number न हो तो SMS नहीं बनेगा। App दोबारा बनाना हो तो `android/build_apk.sh` चलाओ (source `android/` में है)।

### 25. Teacher/Staff Salary SMS + Salary Slip Link (17 Dec 2026)
1. Supabase → SQL Editor → `schema_salary_sms.sql` का पूरा content paste → **Run** (सिर्फ़ एक बार; पूरा `schema.sql` दोबारा मत चलाना)। Migration न चला हो तो app टूटेगा नहीं — salary save हो जाएगी, सिर्फ़ salary SMS नहीं जाएगा; fees/admission SMS चलते रहेंगे।
2. **Salary add होते ही SMS:** teacher/staff की salary (पूरी/partial) या advance देते ही उसके mobile पर SIM से auto SMS जाएगा — नाम, महीना, दी गई रकम, बाकी हो तो बाकी रकम, Details link, Regards: तथागत PSC Academy। जैसे: `Rahul Kumar की October 2026 salary ₹10,000 दी गई है, ₹2,000 बाकी है। / Details: https://manage.tathagatapsc.in/?p=... / Regards: तथागत PSC Academy`
3. **Details link:** बिना login खुलता है, teacher/staff को **सिर्फ़ अपनी** salary slip दिखती है — महीने की salary, उस महीने दी/बाकी, advance बाकी, और हाल की slip में bonus, कटौती, ग़ैरहाज़िरी कटौती, advance कटौती और allowance/deduction heads। दूसरे की salary कभी नहीं दिखेगी। Link parent-link वाला ही system है — expiry (default 180 दिन) और ज़्यादा → **SMS / Parent Link** से बंद (revoke) भी कर सकते हो।
4. **Salary private रहेगी:** salary link सिर्फ़ Admin बना सकता है, और salary SMS/link Principal/Teacher/Staff को list में दिखेंगे ही नहीं। Website पर salary दी तो SMS pending रहेगा — app खोलते ही SIM से जाएगा, या SMS list से one-tap भेजो।
5. **ध्यान रहे:** teacher/staff का **mobile number** भरा होना चाहिए — number न हो तो SMS नहीं बनेगा। Auto SMS बंद किया हो (SMS / Parent Link setting) तो salary SMS भी नहीं जाएगा।

### 26. पूरी देवनागरी / Complete English + बैच-वार उपस्थिति सहेज (17 Dec 2026)
1. **भाषा नियम:** Hindi mode में पूरा app देवनागरी में दिखेगा — बटन, मेनू, संदेश, SMS, पत्र, रसीद छवि सब (जैसे "कृपया पहले टेस्ट जोड़ें।", "सबकी उपस्थिति सहेजिए")। सिर्फ़ नाम, नंबर, ईमेल और link वैसे ही रहेंगे। English mode में complete English — कोई हिंदी शब्द नहीं बचेगा (भाषा बदलने वाला बटन "हिंदी" दिखेगा ताकि वापस आ सकें)। उपस्थिति के P/A/L/H बटन चिह्न हैं, वैसे ही रहेंगे।
2. **SMS भी देवनागरी में:** महीना हिंदी में (जैसे दिसंबर 2026), "विवरण: link", "सादर: तथागत पीएससी अकादमी" (पुस्तकालय में "सादर: तथागत लाइब्रेरी")।
3. **बैच-वार उपस्थिति:** हर batch section के नीचे अपना **"इस बैच की उपस्थिति सहेजिए"** बटन है — सिर्फ़ उसी batch की उपस्थिति सहेजेगी, बाकी batch जैसे हैं वैसे रहेंगे। ऊपर/नीचे वाला **"सबकी उपस्थिति सहेजिए"** भी है — सब batch एक साथ। एक batch सहेजने के बाद वही section खुला रहेगा और "लग चुकी ✓" दिखेगा।
4. **कर्मचारी उपस्थिति:** Teaching और Non-Teaching के अलग-अलग सहेज बटन भी हैं, और **"दोनों की उपस्थिति सहेजिए"** एक साथ वाला भी। पुस्तकालय उपस्थिति एक ही सूची है, उसका एक सहेज बटन पहले जैसा है।
5. कोई SQL/migration नहीं चाहिए — सिर्फ़ website/app refresh कीजिए।

### 27. जन्मदिन शुभकामना SMS (17 Dec 2026)
1. Supabase → SQL Editor → `schema_birthday_sms.sql` का पूरा content paste → **Run** (सिर्फ़ एक बार)। Migration न चला हो तो app टूटेगा नहीं — सिर्फ़ जन्मदिन SMS नहीं बनेगा, बाकी SMS चलते रहेंगे।
2. **अपने आप:** student/teacher/staff के जन्मदिन पर, Admin/Principal के app/website खोलते ही शुभकामना SMS बन जाएगा और app में SIM से अपने आप चला जाएगा। एक दिन में दोबारा नहीं जाएगा। जैसे: `प्रिय Rahul Kumar, आपको जन्मदिन की हार्दिक शुभकामनाएँ! आपका आने वाला वर्ष सुख, स्वास्थ्य और सफलता से भरा रहे। / सादर: तथागत PSC Academy` — नाम जैसा लिखा है वैसा ही आएगा, बाकी शिष्ट देवनागरी।
3. **Dashboard बटन:** डैशबोर्ड के "जन्मदिन — आज / कल" में आज वाले हर नाम के सामने **🎂 शुभकामना भेजिए** बटन है (student, teacher, staff सब)। भेज जाने पर "शुभकामना गई ✓" दिखेगा; नंबर न हो तो "नंबर नहीं है"।
4. **ध्यान रहे:** जन्म-तिथि और मोबाइल नंबर भरा होना चाहिए — नंबर न हो तो SMS नहीं बनेगा। Auto SMS बंद किया हो तो जन्मदिन SMS भी नहीं जाएगा। Website पर बना SMS pending रहेगा — app खोलते ही SIM से जाएगा, या SMS सूची से one-tap भेजिए।

### 28. Reports — batch-wise, date-wise (17 Dec 2026)
1. **कहाँ:** ज़्यादा → **Reports** — छह रिपोर्ट: Student Report Card, Student जानकारी, Parents जानकारी, Student मासिक Attendance, Staff मासिक Attendance, Fee Collection। हर रिपोर्ट अपनी अलग screen पर खुलेगी (one thing, one time), सिर्फ़ Admin/Principal को दिखेगी।
2. **eSkooly वाली कमी नहीं है:** alphabetical क्रम की मजबूरी नहीं — student हर batch के अंदर **admission तारीख़** के क्रम में हैं, attendance **batch/class-wise अलग-अलग section** में है (सब एक साथ नहीं), और fee collection **तारीख़-wise** है, हर दिन का कुल अलग।
3. **Student Report Card:** महीना + batch चुनिए — चुने महीने के test अंक (कुल/पूर्णांक/प्रतिशत), attendance (उपस्थित/अनुपस्थित/छुट्टी + %) और fees (तय/जमा/बाकी) हर student के साथ, batch-wise।
4. **Student / Parents जानकारी:** batch + Active या सब चुनिए — Admission No., class, जन्म-तिथि, mobile, पता; parents में पिता-माता का नाम, mobile और काम।
5. **मासिक Attendance:** महीना चुनिए — दिन-wise P/A/L (staff में H = आधा दिन भी) grid, batch-wise / Teaching–Non-Teaching अलग, कुल और % साथ।
6. **Fee Collection:** तारीख़ से–तक + batch चुनिए — तारीख़-wise जमा entry, हर दिन का कुल, तरीका-wise (Cash/UPI/Bank) कुल, library fees अलग section में और दोनों का कुल।
7. **हर रिपोर्ट पर:** **Print / share / image** (logo वाली छवि समेत) और **CSV** download। कोई SQL/migration नहीं चाहिए — सिर्फ़ website/app refresh कीजिए।

## Section 29 — Lagatar 5 din gairhazir + Inactive record/defaulter (17 Dec 2026)

1. **Lagatar 5 din absent:** Dashboard par "⚠️ लगातार 5 दिन ग़ैरहाज़िर" card
   aur attendance save karte hi prompt — ek tap me parent ko shisht
   Devanagari SMS (naam jaisa likha hai waisa, kitne din se absent,
   "कृपया अकादमी में कॉल करके कारण बताएँ: 89594 83233", सादर: तथागत PSC
   Academy). Usi silsile me dobara prompt/SMS nahi jayega
   (dedupe_key `absent5:<student>:<silsila shuru date>`). Lagatar ka
   matlab attendance lage dinon me bina ruke absent; chhutti/haziri
   silsila tod deti hai, class na lage din ginti me nahi aate.
   Iske liye `schema_absent_sms.sql` ek baar run karna hai.
2. **Inactive ka poora record bina Active kiye:** naam khojne par
   Inactive student bhi list me aata hai; Active/Inactive screen aur
   Alumni list me "पूरा record देखिए" / naam dabakar profile khulta
   hai — fees, is mahine + kul attendance, test history sab dikhta
   hai. Fees jama karne wale picker me Inactive pehle se aata tha,
   profile/defaulter se bhi seedha fees jama hoti hai.
3. **Inactive defaulter:** bina fees diye batch chhoda student
   Inactive ke baad bhi defaulter list me rehta hai — "Inactive —
   batch छोड़ दिया" badge, baki rakam, jama button aur reminder
   SMS/WhatsApp ke saath. Band date pata na ho (purana record) aur
   koi entry na ho to ek mahine ki tay fees baki dikhti hai, record
   gayab nahi hota.

## Section 30 — Inactive ki jama fees hisab me (17 Dec 2026)

Inactive/alumni student ki jama fees hisab, fees report, fee
collection aur dashboard — chaaron me judti hai; inactive karne se
purane mahine ka hisab nahi badalta. Band date pata na ho (purana
record) par us mahine fees entry ho to expected me bhi gina jayega.
Library ka inactive member bhi purane mahine (start se aakhri jama
tak) ke expected me rahega. Report Card me us mahine ke student
aaj inactive hon to bhi dikhenge. Hisab wali list page-page karke
poori aati hai (1000 row ki seema se purani entry nahi chhootegi).

## Section 31 — Roz अनुपस्थित SMS (17 Dec 2026)

Attendance save ke baad prompt: aaj absent sabke naam, ek tap me
sabke abhibhavak ko SMS. Dashboard ki "आज ग़ैरहाज़िर" list me har
naam ke saamne alag button aur upar "सब अनुपस्थित को संदेश भेजिए"
ek tap. Sandesh shisht Devanagari, naam sahit, academy number aur
Regards ke saath; ek din me ek student ko dobara nahi jayega.
Lagatar 5 din wala ho to usi din wahi bada sandesh jayega, do
sandesh nahi. Chhutti (leave) wale ko sandesh nahi jata.

## Section 32 — Batch Subjects (17 Dec 2026)

Batch form me subject tick karke assign hote hain — aam subject
(Hindi, English, Maths, Science, Social Science, Sanskrit, Computer,
Reasoning, General Knowledge, EVS) pehle se tick ke liye aate hain,
naya batch par paanch aam subject bhare milte hain. Har subject ke
poore number (MM) bhi wahin tay hote hain; subject hatana aur naya
jodna dono hota hai. Batch list me subject ke naam dikhte hain.

Test banate samay batch ke subject tick karke chune jate hain — sab
majboori me nahi aate. Tick karte hi subject MM ke saath aa jata hai,
wahan MM badalna, subject hatana aur naya subject jodna bhi hota hai.
"Sab Subject tick kijiye" ek tap me saare le aata hai. Purana test
badalte samay batch badalne se chune subject nahi udte.

Migration: `schema_batch_subjects.sql` (batches.subjects jsonb).
Na chala ho to batch save ho jayega, sirf subject save nahi honge.


## Section 33 — Naya satra, samooh pravesh, tithi-patrak, chhutti, smaran, apna vetan, UPI number (17 Dec 2026)

1. **Naya satra** (Student menu): purana batch chunein, vidyarthi tick
   karein (sab pehle se tick), agla batch + tariq + fees mahina chunein,
   ek saath sab aage badhenge. Har vidyarthi ka batch-parivartan
   record banta hai — purani upasthiti/fees/test purane batch me
   surakshit, nayi upasthiti chuni tariq se, nayi fees chune mahine se.
   Kaksha bhi ek aage badhana tick se hota hai. Undo/Redo chalega.
2. **Ek saath bahut vidyarthi** (Student menu): soochi chipkayein ya
   CSV/TXT file chunein. Pehle jhalak: theek / chetaavni / galti
   panti alag-alag. Dohra vidyarthi (wahi pravesh kramank, ya wahi
   naam+mobile, ya soochi ke andar dohra) chetaavni ke saath aata hai
   aur apne aap chuna nahi hota. Galti wali panti nahi judegi.
   Namoona soochi download bhi hai. Undo se sab hat jayenge.
3. **Pariksha tithi-patrak** (Test/Exam menu): naam, batch,
   vishay-tariq-samay ki panti (batch ke vishay pehle se aa jate
   hain). Sahjein, dekhein, chhaapein, chhavi banayein, ek dabav me
   sab abhibhavak ko SMS, ya ek-ek karke WhatsApp. Student/parent
   portal me apne batch ka tithi-patrak dikhega.
4. **Chhutti suchna** (Test/Exam menu): tariq (ek din ya samay-seema)
   aur karan likhkar sab abhibhavak ko ek saath SMS — ek number par
   ek hi. Batch chunein to sirf usi batch ko. Suchna-patt par bhi
   lag jati hai.
5. **Fees smaran apne aap**: 5 tariq ko (7 antim tariq se pehle)
   jinki fees baki hai, unhe smaran SMS — app khule to apne aap,
   website par pehle poochhkar. Ek mahine me ek vidyarthi ko dobara
   nahi jayega.
6. **Pustak vapsi smaran**: samay beet jaye to sadasya ko SMS apne
   aap (ek kitab par hafte me ek baar se zyada nahi); der wali soochi
   me haath se bhejne ka button bhi hai.
7. **Teacher/staff apna drishya** (Test/Exam menu): apne login me
   sirf apni samay-saarini aur apna vetan (mahine ka vetan, agrim
   baki, har bhugtan). Dusre ka kuch nahi dikhega — database niyam
   bhi sirf apni panti deta hai. Samay-saarini screen par bhi
   teacher ko sirf apni class dikhegi.
8. **UPI number**: Settings me UPI ID ke saath "UPI mobile number"
   bhi hai — sirf number bharein to bhugtan number@upi par jayega.
   "UPI par dikhne wala naam" jo bharein, wahi bhugtan link aur QR
   me dikhega; neeche jhalak me dikh jata hai ki paisa kahan jayega
   aur naam kya dikhega.

Migration: `schema_exam_sheet.sql` (exam_sheets table, SMS ke naye
prakar exam_sheet/holiday/book_return, teacher/staff ke apne vetan
ke niyam). Na chala ho to tithi-patrak sahjna band rahega (banana-
bhejna chalega) aur naye SMS nahi banenge; baaki system chalega.

## Section 34 — Chhota SMS, ek SMS ek hi gine (17 Dec 2026)

- Devanagari SMS 70 akshar tak ek ginta hai, usse lamba 67-67 ke
  hisso me 2 gin jata hai. Isliye sab template chhote: sirf pehla
  naam, chhota mahina (दिसं), bina comma rakam, hastakshar sirf
  jagah ho tabhi. Har template ke chhote variants hain — pehla jo
  70 ke andar aaye wahi jata hai.
- Link bina https ke: `manage.tathagatapsc.in/?<token>`, token
  32 akshar se 10 akshar (base62 random). Purane `?p=` lambe link
  bhi chalte hain. Iske liye `schema_sms_short.sql` chalana hai;
  na chale to purana lamba token aayega aur SMS 2 gin sakta hai.
- Pariksha tithi-patrak SMS me sirf suchna aur link jata hai;
  tariqein link kholne par dikhti hain (parent view me batch ka
  tithi-patrak jud gaya hai).
- SMS screen par har SMS ki lambai (akshar) aur sankhya (kitne SMS
  ginega) dikhti hai; 1 se zyada ho to chetaavni ka nishan.

## Section 35 — Praman-patra / Pravesh-patra (17 Dec 2026)

- Zyaada -> Praman-patra / Pravesh-patra (Admin/Principal). Student
  profile se bhi praman-patra khulta hai.
- Praman-patra: student khojkar chunein, prakar (yogyata, bhagidari,
  pathyakram poorn, charitra, anya), karan/upalabdhi, tariq. Logo
  wali image, print, share, WhatsApp/SMS — maujooda document system se.
- Pravesh-patra: test ya pariksha tithi-patrak chunein, batch ke sab
  sakriya vidyarthiyon ke admit card — ek-ek karke ya sab ek sath
  print (har card alag page), image/share, aur sab abhibhavakon ko
  ek tap me chhota SMS link (link kholne par parent view me
  tithi-patrak dikhta hai).
- Migration: `schema_certificate_admit.sql` (SMS prakar admit_card).
  Na chala ho to praman-patra/pravesh-patra/print/image chalega,
  sirf pravesh-patra SMS nahi banega.

## Section 36 — Fees kisht, library jurmana, dastavej (17 Dec 2026)

1. **Fees ki kisht** (Fees menu): student, rakam, tariq, note se ek
   kisht, ya kul rakam + kishton ki sankhya + pehli tariq se poori
   yojana (har mahine wahi tariq, bachi rakam aakhiri kisht me).
   Baki / poori jama / maaf ki gayi alag-alag dikhti hain, tariq
   beeti kisht laal. "Jama kijiye" fees jama screen par baki rakam
   bhar deta hai — normal fees entry aur receipt banti hai, kisht me
   jama jud jata hai, hisab dohra nahi hota. Tariq se 2 din pehle aur
   tariq beetne par hafte me ek baar smaran SMS apne aap (app me seedha,
   website par pehle poochhkar); haath se bhi smaran bhej sakte hain.
   Student profile me bhi kishten dikhti hain. Badalna, maaf karna,
   hatana — sab yahin se, Undo/History ke saath.
2. **Library jurmana**: library setting me "deri ka jurmana (₹ prati
   din)" (default ₹5, 0 = band) aur "chhoot ke din". Der wali kitab
   par aaj tak ka jurmana dikhta hai. Wapsi par rakam badal sakte
   hain aur teen vikalp: jurmana lekar wapsi, baki rakhkar wapsi,
   maaf karke wapsi. Baki jurmana Library Fees screen par alag list
   me — wahan se jama (receipt ke saath) ya maaf. Jurmana jama
   library_payments me kind='fine' se aata hai: hisab me aay ginega,
   par library fees ke baki/report me nahi ginega. Pustak vapsi
   smaran SMS me jurmana bhi jata hai (ek SMS ke andar).
3. **Dastavej** (student profile aur library member dono ke):
   Aadhaar, photo, praman-patra, ank-soochi, anya — tasveer ya PDF.
   Har file adhiktam 300KB: tasveer browser me hi chhoti ho jati hai
   (1600px tak, quality ghata-ghata kar), PDF 300KB se badi ho to
   upload nahi hogi aur saaf sandesh aayega. Isse Supabase ki jagah
   nahi bharegi; kul dastavejon ki jagah screen par dikhti bhi hai.
   Har dastavej par Dekhiye / Utariye / Hataiye — hatane par pushti
   ke baad file storage se bhi hat ti hai, jagah khaali ho jati hai,
   aur woh wapas nahi aata. Student ke dastavej sirf Admin/Principal
   ko; library member ke dastavej library-manage tick wale ko bhi.
   File private bucket 'documents' me rehti hai (300KB ki seema
   database taraf se bhi), sirf signed link se khulti hai.

Migration: `schema_installment_fine_documents.sql`
(fee_installments, academy_documents, library_settings me
fine_per_day/fine_grace_days, book_issues me fine wale column,
library_payments me kind/book_issue_id, 'documents' bucket,
SMS prakar installment_reminder). Na chala ho to kisht/dastavej
screen par "abhi chalu nahi hai" aayega, kitab wapsi bina jurmana
darj hue hogi, baaki system chalega.

## Section 37 — Vyavhaar tippani (17 Dec 2026)

- Student profile me "Vyavhaar tippani": tariq, prakar (achhi baat /
  buri baat), tippani. Admin/Principal sab student ki; teacher sirf
  apne batch (profile_batches tick) ke student ki likh/dekh sakta
  hai. Badalna/hatana Admin/Principal sabki, teacher apni likhi hui;
  Undo/History ke sath.
- "Abhibhavak ko dikhe" tick (pehle se tick) ho to tippani parent
  portal (student/parent login, profile me) aur parent link (SMS
  wala link) dono par dikhti hai — haal ki 20. Tick hata do to
  tippani sirf academy ke andar rahegi.
- SMS vikalp: "sahajate hi abhibhavak ko sandesh bhejiye" tick, ya
  har tippani par "Abhibhavak ko bhejiye" button. Chhota sandesh:
  pehla naam + achha vyavhaar/vyavhaar suchna + tariq + link;
  poori tippani link par dikhti hai. Ek din me ek tippani ka sandesh
  dobara nahi jata. Sandesh jayega to "abhibhavak ko dikhe" apne aap
  tick ho jata hai.
- Migration: `schema_behaviour_notes.sql`
  (student_behaviour_notes table, can_note_student helper, SMS
  prakar behaviour_note, parent_view me tippaniyan). Na chala ho to
  profile me "abhi chalu nahi hai" aayega, baaki system chalega.

## Section 38 — Medha soochi (17 Dec 2026)

- Test list me har test par aur Result screen par "Medha soochi"
  button. Test ke marks se batch ka kram: sthan (barabar ank par
  ek hi sthan), ank/kul ank, pratishat. Upar sheersh teen (padak
  ke sath) alag, phir poori soochi; anupasthit alag panti me.
- Medha soochi document screen par khulti hai: logo wali image,
  print, share — maujooda document system se.
- "Sab abhibhavakon ko sandesh bhejiye": marks wale har student ke
  abhibhavak ko chhota SMS (pehla naam + sthan + link, ek hi SMS
  ginega). Ek din me ek test ka sandesh dobara nahi jata. Link
  kholne par parent view me batch ke haal ke test ki medha soochi
  dikhti hai, apna bachcha alag nishan ke sath.
- Migration: `schema_merit_list.sql` (SMS prakar merit_list,
  parent_view me medha soochi). Na chala ho to medha soochi,
  image, print, share chalega; sirf SMS nahi banega aur parent
  link par soochi nahi dikhegi.

## Section 39 — Poori prati, pravesh soochi, majboot kootshabd, kul jama (17 Dec 2026)

- Zyada -> Poori prati (sirf Admin): ek sparsh me sari jankari ek
  sheet wali file (.xlsx) me utarti hai — har table ki alag sheet,
  pehli sheet me tariq aur har table ke record ki sankhya. File
  kholkar aasani se dekhi ja sakti hai; "Sajha kijiye" se Drive /
  WhatsApp me rakhi ja sakti hai. Har maheene yaad: aakhiri prati
  ko 30 din se zyada ho jaye to dashboard par Admin ko suchna aur
  "Abhi utariye" button. Aakhiri prati ki tariq app_settings
  (last_backup_at) me rehti hai.
- Vaapas chadhana: wahi file chun kar "Vaapas chadhaiye" — do baar
  pushti, phir har table ke record upsert (wahi record badal
  jayega, naya jud jayega, abhi ka kuchh hatega nahi). Profiles
  file se nahi bante (pravesh khaata alag hai). SMS kataar aur
  abhibhavak link jaanboojh kar prati me nahi liye gaye, taaki
  purane sandesh dobara na jayein. Photo/dastavej ki filein prati
  me nahi hain, sirf unki jankari hai.
- Kisne kab pravesh kiya: har login par login_history me ek panti
  (naam, email, bhoomika, upkaran, samay); soochi sirf Admin ko
  Poori prati wali screen par. Migration: schema_login_history.sql.
  Na chala ho to soochi par "abhi chalu nahi hai" aayega.
- Majboot kootshabd: naya khaata aur kootshabd badlaav par kam se
  kam 8 akshar aur ank bhi zaroori.
- Kul jama sirf Admin ko: dashboard ka "is maheene fees aayi",
  fees chart aur andaza/jama/baki, fees report ke kul yog, fee
  collection report ke din ka kul aur kul jama, hisab ke kul yog
  (mahina, saal, shreni-wise kharcha) Principal ko nahi dikhte.
  Principal fees jama kar sakta hai; haal ki jama fees aur fee
  collection report me use sirf apni jama ki hui pravishti dikhti
  hai. Baki (due) soochi Principal ko pehle jaise dikhti hai.

## Section 40 — Admin dohari pushti (17 Dec 2026)
- Settings (sirf Admin) me "Dohari pushti": chalu karne par QR
  aur gupt kunji dikhti hai, phone ke Authenticator app se scan
  karke 6 ank ka code dalne par chalu hoti hai.
- Uske baad pravesh par kootshabd ke baad phone ka 6 ank ka code
  bhi lagega (Supabase Auth TOTP, koi migration nahi chahiye).
- Band karna bhi wahi se, pushti ke baad.
- Phone kho jaye to code nahi milega — gupt kunji kagaz par
  likhkar surakshit rakhna zaroori hai, screen par likha bhi hai.

## Section 41 — Sundar dashboard: student/parent + teacher (17 Dec 2026)
- Tathagata ne eSkooly profile ke screenshot bheje: student aur
  teacher apne login me us se achha dashboard dekhein.
- Student/Parent portal ka pehla screen ab dashboard hai: upar
  hari patti me photo/naam/batch/kaksha/pravesh kramank, phir
  1) Upasthiti report — gol ghare me kul din (haazir/chhutti/
  gairhaazir rang se), kul pratishat aur is maheene ka pratishat
  alag ghare me, aaj/kal ki upasthiti, neele/baingani/laal card
  (kul + is maheene), 2) Vishayvaar test report — har vishay ke
  kul test/kul ank/mile ank, gol pratishat aur patti, 3) Fees
  report — mahina-wise jama rakam "Jama" gole ke sath, baki ho
  to laal "Baki" sabse upar. Neeche pustakalay seat aur
  soochnaon ki sankhya, phir purana menu (profile/attendance/
  fees/test/timetable/notice/library/online fees) jaisa tha.
- Iske liye portal ab poori upasthiti laata hai (pehle sirf is
  maheene ki), taaki kul pratishat sahi bane. RLS se sirf apne
  bachche ki hi aati hai.
- Teacher/staff ka "Mera Dashboard" (More me): photo/naam/post,
  upasthiti report waisi hi (apni teacher/staff upasthiti se,
  aadha din aadha gina), aaj ki kaksha, poori samay-saarini,
  vetan report — mahine ka vetan, is maheene mila ya nahi,
  agrim baki, mahina-wise +bonus −katauti aur "Mila" gola.
  Sirf apna vetan; dusre ka nahi.
- Rang academy ke hare rang me, mobile par saaf. Paath poori
  Devanagari, English anuvaad jode gaye. Koi migration nahi.

## Section 42 — Poori jaanch ke sudhaar (17 Dec 2026)
- Tathagata ne kaha: ek baar check kar lo galat sahi sab. Chaar
  hisso me jaanch hui (screen/button/bhasha, paisa hisab,
  upasthiti/library/SMS, suraksha/RLS). Mile sudhaar:
- Batch samay: ek hi naam ke do function the, samay galat text
  me save ho raha tha ("4:00 dopehar") — theek.
- Aadha din report me H nahi ginta tha; teacher ke apne dashboard
  me mahine ka vetan khali dikhta tha — dono theek.
- Fees khata mahina-dar-mahina: advance ke beech wale mahine ka
  baki gayab ho jata tha, zyada jama credit aage nahi ghatta tha,
  late fee mahine ke hisab se (aage ki fees pehle dene par nahi,
  purane mahine par lagega), gap overlap do baar nahi ghatega.
- Library baki shuru se ab tak (purana mahina + inactive bhi),
  hisab me dusre session ki pravishti nahi ghusegi, advance
  katauti purane se pehle ghategi, manzoor chhutti ki katauti
  nahi lagegi, kisht ki tariq mahine ke ant par sahi, portal me
  aanshik jama alag dikhega.
- Dohari pushti galti par band darwaza (pehle khul jata tha),
  band karne par bhi code lagega. Bulk jodne ka undo/redo theek.
  Role student karne par batch/library adhikaar saaf.
  Vyavhaar tippani dusre student par nahi chali jayegi.
  Chhutti suchna ab notice board/portal par bhi aayegi.
- SMS: bhejने se pehle daava (do phone ek SMS dobara nahi),
  naye SMS atke nahi rahenge, har SMS 70 akshar ke andar pakka.
- Bhasha: English me Hindi shabd ke beech me ghuskar bigadna band,
  mahine ke chhote naam sahi, safalta sandesh hara.
- Migration schema_audit_fixes.sql: SMS 'sending' status,
  logo/UPI (mobile samet)/terms sab login ko, profile link aur
  parent link pehchan sirf Admin badle, batch/library adhikaar
  sirf teacher/staff role par.
- Baki jaanch me mile kuchh aur mudde report me diye gaye hain
  (kul jama RLS se bhi band karna, badi list ki seema, aadi) —
  ve agle charan ke hain, vyavastha chalti rahegi.

## Section 43 — Patra/dastavej hamesha Devanagari (17 Dec 2026)
Tathagata ka niyam: patra aur dastavej hamesha poori Devanagari
me, English anuvaad band. Pehle English mode me admission letter
shabd-dar-shabd badalkar bigad jata tha ("Batches of months of
fees", "Monthly fees (देना is)"). Ab:
- Sab dastavej (pravesh patra, niyukti patra, pehchan-patra,
  fees/library raseed, parivar raseed, vetan parchi/suchi,
  parinaam patra, medha suchi, fees report, report patra,
  pariksha tithi-patrak, praman-patra, pravesh-patra) poori
  Devanagari me bante hain — screen, print, chhavi, WhatsApp/SMS
  sab par wahi. Naam/batch/vishay jaise likhe hain waise rahenge.
- Dastavej screen aur print hisse par bhasha-anuvaad nahi chalta
  (data-no-i18n), isliye English mode me bhi patra nahi bigdega.
- Default shartein (pravesh + niyukti) poori Devanagari; purani
  mili-juli default sahेजी ho to nayi Devanagari default lagegi,
  apni likhi shartein waise hi rahengi.
- Koi migration nahi chahiye.

## Section 44 — 18 sudhaar (18 Dec 2026)

Tathagata ki 18 Dec ki soochi ke 18 sudhaar:

1. **Abhibhavak link = poora dashboard**: profile, kul + is mahine ki
   upasthiti (gol ghare/card), vishayvaar test report + haal ke test,
   fees report + raseed, tithi-patrak, samay-saarini, soochnaein,
   vyavhaar tippani, medha soochi, library seat/fees/li hui kitaabein.
   Migration `schema_parent_dashboard.sql` chalana hai; na chala ho to
   purani jaankari dikhegi, naye hisse khali rahenge.
2. **Dharm drop-down** (Hindu/Muslim/Isai/Sikh/Bauddh/Jain/Nastik/Anya);
   purani value list me na ho to "Anya" me waisi hi sambhalti hai.
3. **Pravesh kramank**: upar saaf label + udaharan; naye student par
   agla kramank (jaise 101-26) apne aap bharta hai, dohra kramank
   save nahi hota.
4. **Varg drop-down** (Samanya/OBC/SC/ST/EWS/Anya); purane Obc/UR/St
   jaise likhe apne aap sahi vikalp me aate hain.
5. **Fees drop-down**: "Batch ki fees" ya "Nayi fees daliye"; nayi
   chune par rakam ka khana khulta hai, batch fees hint me dikhti hai.
6. **Photo crop**: student/teacher/staff photo chunte hi gola khulta
   hai — ungli se khiskaiye, paimaane se bada-chhota kijiye, sirf
   chehra rakhe; photo 300x300 hokar 30 KB ke andar chhoti ho jati hai.
7. **Niyukti patra dono bhasha me seedha banta hai**: Hindi me poora
   Hindi, English chune par poora English (shabd-dar-shabd anuvaad
   kabhi nahi). English shartein Settings me alag se badli ja sakti
   hain (`joining_terms_en`).
8. **Pravesh patra ki shartein hamesha Hindi Devanagari** — app
   English me ho tab bhi, kyunki bahut se abhibhavakon ko English
   samajh nahi aata.
9. **Niyukti shartein naram/shisht** bhasha me (Hindi + English dono);
   purani default sahेजी ho to nayi naram default apne aap lagegi,
   apni likhi shartein waise hi rahengi.
10. **Sadasya jodne ka button**: form ab saamne khulta hai aur wahi
    scroll ho jata hai (pehle page upar chala jata tha, form neeche
    khulta tha aur dikhta hi nahi tha).
11-13. **Tooti bhasha ka mool ilaaj**: anuvaad ab hamesha MOOL paath
    se hota hai, badle hue paath par dobara nahi chalta. Pehle har
    bhasha-badlaav par paath aur bigadta tha ("chhutti (chhutti)...",
    "of/then/be", "hataye gone"). Neeche ke button, "sab batch",
    khoj wali panti, library upasthiti wali panti — sab saaf.
14. **Glitch (video)**: do kaaran the — anuvaad 40ms der se chalta
    tha (pehle English, phir Hindi jhilmilata tha) aur menu har baar
    dobara banta tha. Ab anuvaad turant (paint se pehle) hota hai aur
    wahi menu dobara nahi banta.
15. **Student ke naam par dashboard**: upasthiti gol ghare/card,
    vishayvaar test, fees card — eSkooly jaise roop me, neeche poori
    jaankari pehle jaisi.
16-17. **Login/forgot email**: code me link ka pata sahi hai
    (manage.tathagatapsc.in). Email na aane ka kaaran muft email seva
    ki seema hai (bahut kam email, sirf team ke pate par) — iska
    ilaaj vyavastha ke bahar hai (email pushti band karna ya apni
    email seva jodna). App me "pushti email phir bhejiye" vikalp aur
    saaf sandesh jod diye gaye hain; takneeki shabd nahi dikhte.
18. Glitch video dekhkar hi 14 theek kiya gaya (menu khulna-band hona
    aur bhasha jhilmilana).

Migration: sirf `schema_parent_dashboard.sql` (parent_view dobara).
Baaki sab bina migration ke chalega.

## Section 45 — App se WhatsApp share (19 Dec 2026)

Kaaran: app WebView me hai. (1) WhatsApp link `target="_blank"` the
aur WebView me naye panne wale link band the — dabane par kuchh hota
hi nahi tha. (2) WebView me `navigator.share` hota hi nahi, isliye
image share sheet nahi khulti thi, sirf download hota tha.

Theek kiya:
- Android: `setSupportMultipleWindows(true)` + `onCreateWindow` —
  naya panna wala link (wa.me, tel:, sms:, window.open) bahar ke
  app me khulta hai. Text WhatsApp seedha number par jata hai.
- Android bridge me `shareText` aur `shareFile(base64, naam, mime)`
  jode; file cache/shared me rakhkar `SharedFileProvider`
  (authority `in.tathagatapsc.manage.files`, exported=false) se
  share sheet khulti hai — WhatsApp chuna ja sakta hai.
- Website: dastavej image, raseed text aur poori prati share pehle
  bridge se, na ho to purana browser rasta. Browser par koi badlav nahi.
- APK version 1.1 (code 2), wahi debug.keystore — update ki tarah
  install hoga, login/data bana rahega. Tathagata ko naya APK
  install karna hoga; sirf website push se app wala hissa nahi badlega.

## Section 46 — Janmdin SMS: button se, template edit (19 Dec 2026)

Tathagata ki maang par:
- Janmdin SMS ab apne aap NAHI jayega — app/website khulne par
  automatic bhejna band kar diya (`checkBirthdaySms` hataya).
  Dashboard ke janmdin hisse me aaj ke vyakti ke saamne chhota
  button "🎂 शुभकामना भेजिए" hai (sirf Admin/Principal ko dikhta
  hai); dabane par hi SMS jayega. Gaya ho to "शुभकामना गई ✓"
  dikhega aur dedupe se ek din me dobara nahi jayega.
- Button se bheja gaya SMS auto-SMS band hone par bhi jayega
  (`queueSms` me `manual` rasta); baaki SMS (fees, absent aadi)
  pehle jaise hi hain. Auto SMS wale tick ke label se "janmdin"
  hata diya gaya.
- Template Admin Settings (Settings / Data) me badal sakta hai:
  "🎂 जन्मदिन SMS — संदेश बदलिए". Naam ki jagah `{naam}` likhna
  hai, bhejte samay pehla naam apne aap bhar jata hai. Default
  wahi purana: "प्रिय {naam}, जन्मदिन की हार्दिक शुभकामनाएँ!
  -तथागत अकादमी". Neeche namuna aur akshar/SMS ginati dikhti
  hai; 70 akshar se lamba ho to "2 SMS ginega" ki chetavni, aur
  {naam} na likha ho to uski bhi chetavni dikhti hai.
- Template `app_settings` me key `birthday_sms_template` se
  save hota hai — koi naya migration nahi chahiye.

## Section 47 — Glitch theek + academy naam ek line me (19 Dec 2026)

Tathagata ke video par:
- Reload par login screen ki jhalak band: shuru me sirf boot
  loading card dikhta hai, login screen chhupi rehti hai. Session
  janch ke baad hi sahi screen khulti hai — login ho to dashboard/
  portal/MFA, na ho to login. Parent link aur password-reset link
  par bhi boot band hokar wahi screen khulti hai. Jaanch fail ho
  to login screen dikhti hai, boot par atakta nahi.
- Tab badalne par menu ke shabd chadhna band: menu/accordion ki
  unchai wala animation hataya; `buildMenus` ab sirf khule tab ka
  menu + desktop sidebar banata hai (saare tab ek saath nahi);
  bhasha-anuvaad ek pal ke badlaav ek baar me karta hai.
- Header me academy ka naam ek seedhi line me (`nowrap`, font
  screen ke hisab se chhota), kata nahi; user naam/role neeche
  chhota. Desktop mode me bhi wahi niyam.

## Section 48 — Professional SMS page, teacher dashboard, admission adhikaar, guide (19 Dec 2026)

- SMS / Parent Link page saaf: lambi vyakhya hati, peeli patti
  (badge) ab page ke andar wrap hoti hai, tick apni line me,
  din + Save ek saath. Parent link ke din ab app_settings
  `parent_link_days` me save hote hain (sab phone par ek jaise),
  badalna sirf Admin — Principal/Teacher ko woh hissa dikhta hi
  nahi, data level par bhi insert/update sirf super admin.
- Teacher/staff login par pehli screen uska apna dashboard
  (aaj ki class, samay-saarini, apni upasthiti, apna vetan);
  menu naam "मेरा डैशबोर्ड". Dashboard tab me bhi wahi entry,
  Admin wale card teacher ko nahi dikhte.
- User / Rights me naya tick "Admission ka adhikaar": tick wala
  teacher naya student jod sakta hai (form + save + photo +
  admission letter + SMS), bina tick wala nahi. Fees/hisab/
  vetan isse nahi khulta. Purane student ko badalna Admin/
  Principal hi karega.
- Full Backup hisse me sirf kaam ki line + button. Poori guide
  alag: app me Zyaada → Settings → Upayog margdarshika (kholna/
  utaarna dono), aur file
  `~/workspace/your_files/Tathagata-PSC-Academy-Vyavastha-Guide.txt`.
- Bhasha: role wali line, "share do", SMS akshar ginati,
  Cancelled badge, UPI placeholder kata hua — sab theek.
  UPI ke teen khane phone par ek ke neeche ek.
- Migration: `schema_admission_right.sql` Supabase SQL Editor
  me ek baar Run karna hai (profile_rights check me 'admission',
  students insert/select, photos insert/update, app_settings
  select me parent_link_days). Migration se pehle admission
  tick save nahi hoga aur teacher ka admission data level par
  rukega; baaki sab chalega.

## Section 49 — Phase 1: theme + bhasha safai (19 Dec 2026)
Spec Section 1/5 ke hisab se: rang tokens (#15803d, #14532d, #e6f5ec, gold #c8a23a, bg #f2f6f3), Inter+Noto Sans Devanagari, line-height 1.6, card radius 18, button/input radius 12, button min-height 44px, heading par sunehri patti, focus ring, reduced-motion. Bhasha: Kiraya/Bijli -> किराया/बिजली, किश्त -> किस्त, कूटशब्द -> पासवर्ड, पुस्तकालय -> लाइब्रेरी, ग़ैरहाज़िर -> अनुपस्थित, हाज़िरी -> उपस्थिति, Fees/Library (manual) -> फीस/लाइब्रेरी (हाथ से), naam@upi -> name@upi. Poori suchi typo-changes.md me. Logic/data nahi badla.

## Section 50 — Phase 2 navigation (19 Dec 2026)
- Mobile bottom tabs role-wise, zyada se zyada 5: Admin/Principal — Dashboard, Students, Attendance, Fees, More (Library More ke andar); Teacher — Dashboard, Attendance, Students, More; Staff — Dashboard, Students, Library (adhikar ho to), More. Parent portal alag hi hai.
- Bottom tab emoji ki jagah ek jaise SVG icon.
- Upar search (Ctrl+K bhi), "+ Quick add" aur notification centre; search naam/mobile/Admission No. se student profile kholta hai.
- Android/browser Back: history.pushState se pichle tab par wapas, app seedha band nahi hoti.

## Section 51 — Phase 3 dashboard (19 Dec 2026)
- Admin/Principal dashboard: namaste + tarikh, KPI card (aaj ki vasuli kal se tulna ke saath, mahine ki vasuli/lakshya %, kul bakaya, aaj upasthiti %, naye pravesh, khuli poochtaachh) — card dabane par sambandhit screen khulti hai.
- Kul vasuli sirf Admin ko: Principal ko vasuli KPI aur batch-vasuli chart nahi dikhte, "kul jama sirf Admin ko" sandesh aata hai.
- "Aaj kya karna hai" suchi: kisst dey, 5 din anupasthit, upasthiti baki batch, online bhugtan pushti, library kitab der se — ek-tap button ke saath; kuch na ho to "sab theek hai".
- Batch-wise vasuli chart (jama/baki patti) maujooda loaded data se; naya RPC nahi banaya.
- Teacher dashboard me "Aane wale test" hissa joda. Parent dashboard pehle se dash-hero/ring wala hai, vaisa hi rakha.

## Section 52 — Phase 4 student/profile/fees/attendance (19 Dec 2026)
- Vidyarthi suchi: filter chips (sab, fees baki, fees poori, ladke, ladkiyan), ginati, card roop me suchi, fees-baki badge, call/WhatsApp button, 50-50 karke "aur dikhaiye".
- Profile ke andar tabs: Saransh, Fees, Upasthiti, Ank, Dastavej (vyavhar tippani dastavej tab me). Ek samay ek tab.
- 3-tap fees: kadam patti (vidyarthi, rakam, jama), Cash/UPI/Bank chip button, chipka hua bada jama button, raseed par WhatsApp/SMS/image ke saath "Agla vidyarthi" button.
- Tez upasthiti: kal/kal date button, kul/haazir/anupasthit saransh, chipka hua bada "Sahajiye (X anupasthit)" button.
- Save ke baad poora refreshAll kam: fees jama aur vidyarthi save par sthaniya update (cache/suchi taza), upasthiti pehle se sthaniya thi. Baaki jagah suraksha ke liye refreshAll vaisa hi hai.

## Section 53 — Phase 5 i18n + dark mode neev (19 Dec 2026)
- Key-based i18n: `T` shabdakosh + `t(key, vars)` + markup me
  `data-i18n` / `data-i18n-ph`. Login, dashboard, fees aur
  attendance screens ke heading/label/button ab poore vaakya ke
  roop me ek key se aate hain — aadhi Hindi aadhi English line
  in screens par band. Dashboard ka namaste bhi `t("dash.greet")`
  se, naam jaise likha vaisa hi.
- Baaki screens abhi purani shabd-anuvaad vyavastha par hain;
  nayi screen/line jodte samay `T` me key jodkar `data-i18n`
  lagana hai, dheere-dheere sab yahin aayega.
- Rang CSS variables me: `--surface`, `--surface-soft`,
  `--on-accent`, `--danger-soft`, `--amber-soft`,
  `--accent-hover`, `--chart-alt`, skeleton rang. Style hisse ke
  seedhe `#fff` aadi in variables se badle.
- Dark mode toggle header me 🌙/☀️, default light, pasand
  `localStorage` me yaad. Dastavej (raseed/ID card/print) dark
  me bhi safed hi rahenge.

## Section 54 — Phase 6 nayi suvidhaayein (19 Dec 2026)
- Suchna kendra 🔔 poora: kist dey, online bhugtan pushti,
  library kitaab der se, poochtaachh follow-up, pending SMS,
  aaj janmdin — har suchna par "Dekhiye" button seedha usi
  screen par le jata hai. Kuchh na ho to "Sab theek hai".
- Undo toast: button par "Poorvat keejiye", 10 second dikhta hai.
- Poochtaachh board (Kanban): Suchi/Board toggle, sthiti ke
  stambh (nayi, baat hui, aaye, pravesh, man nahi), ◀ ▶ se
  sthiti badle, upar kul poochtaachh / pravesh / pravesh dar %.
  WhatsApp button me pehle se bhara shisht sandesh.
- Test vishleshan: result screen par kaksha ausat, vishay-vaar
  ausat ki patti, sabse kamzor vishay.
- WhatsApp ek-tap, page-dar-page suchi (20-20) aur Back button
  pehle se the, vaise hi rakhe.
- Homework/study material aur Drive auto backup nahi jode
  (Tathagata mana kar chuke hain). Koi migration nahi chahiye.

## Section 55 — Library sadasya ka link aur dashboard (19 Dec 2026)
- Pehle se tha: library pravesh, fees jama aur reminder SMS me sadasya
  ka apna link jata tha (token hash, band karne ka option SMS screen
  par), link par seat, is mahine jama/baki aur raseed dikhti thi.
- Ab joda: sadasya suchi me "📩 Link bhejiye" button (haath se, ek din
  me ek baar, ek SMS count, -laibrary hastakshar), aur link par poora
  library dashboard — profile (seat, shuru tarikh, chalu/band),
  upasthiti (aaj/kal, is mahine, kul, %), mahine-vaar fees jama/baki
  (12 mahine), raseed, li hui kitabein vaapsi tarikh ke saath,
  jurmana baki, suchna. Sirf usi sadasya ki jankari.
- Migration: schema_library_member_link.sql ek baar Run karna hai
  (parent_view me kitabein/jurmana/upasthiti/fees-mahine/suchna aur
  naya SMS prakar library_link). Migration se pehle purana link
  pehle jaisa khulega, naya hissa khali dikhega.

## Section 56 — Upasthiti popup hata, SMS button, Logout Settings me
- Batch upasthiti save ke baad aane wala confirm popup hata diya.
- Upasthiti page ke neeche aaj anupasthit vidyarthiyon ki suchi aur
  'Abhibhavkon ko SMS bhejiye' button; dashboard par bhi button suchi
  ke neeche. Dabane par hi SMS, ek din me ek baar, gaya ho to badge.
- Logout header se hatakar More > Settings > Log out card me laal
  button; parent portal ke menu me bhi laal logout button.

## Section 57 — Inactive/Delete par naam, image share tez
- Student, library member, teacher, staff ko Inactive/Delete aur
  student ko Alumni karne se pehle poora naam likhna padega; naam
  sahi mile tabhi hoga (bade-chhote akshar ka fark nahi). Galat naam
  par saaf sandesh, kuch nahi badlega. Active karna aasan raha.
  Student Inactive wale modal me naam ka khana hai.
- Document image: dastavej khulte hi peeche taiyar (prewarm + cache),
  1080px PNG ki jagah 810px JPEG (quality 0.82) — padhne me saaf,
  file halki, WhatsApp share turant. Font ke liye 300ms se zyada
  rukna nahi, photo cache aur 1.5s timeout.

## Section 58 — v2 Phase C (19 Dec 2026)
Header mobile par ek panti: logo + naam ek line, khoj, ghanti, avatar menu (bhasha, dark/light, logout andar). Quick add neeche-daaein gol FAB (+). Student profile: chips (batch=class ho to ek chip), 4 gol kriya button Call/WhatsApp/Fees/Badliye + aur menu, tabs sticky scroll (active tab apne aap dikhe), fmtDate se tarikh, khali jankari (family/gap/batch-history/library) na dikhe. Upasthiti card: ek bada ring, kul/is mahine saaf label, is mahine progress bar, pichhle 7 din ki patti (aaj par sunehri ring).

## Section 59 — v2 Phase D: दस्तावेज़ letterhead (19 Dec 2026)
- प्रवेश-पत्र, रसीद (फीस/लाइब्रेरी/परिवार), ID card, प्रमाण-पत्र, प्रवेश-पत्र (admit), वेतन पर्ची, नियुक्ति पत्र — एक letterhead: logo, तथागत PSC अकादमी बड़े अक्षर, पता/फ़ोन, सुनहरी रेखा, शीर्षक + क्रमांक + दिनांक (fmtDate), footer।
- प्रवेश-पत्र: विद्यार्थी तालिका + फ़ोटो frame, शर्तें क्रमांकित, अभिभावक/प्राचार्य हस्ताक्षर रेखा; मासिक फीस भरी हो तो रकम, न हो तो "अकादमी में तय करके बता दी जाएगी"।
- दस्तावेज़ भाषा चयन ऊपर हिंदी/English (रसीद/ID/प्रमाण/प्रवेश-पत्र/वेतन), UI भाषा अलग। प्रवेश-पत्र की शर्तें हमेशा हिंदी देवनागरी नियम के कारण प्रवेश-पत्र हमेशा हिंदी।
- Print: letterhead HTML A4 एक पन्ना (button/notice print में नहीं), mobile पर चौड़ाई अनुसार। Button पट्टी छोटी professional grid।

## Section 60 — v2 Phase E speed (19 Dec 2026)
- Selective refresh: `refreshTables([...])` — save par sirf badli table taza hoti hai (26 jagah: student inactive/gap/batch-change, fee heads, test, timetable, teacher, batch, library setting/member, kitab/issue/jurmana, kist, rights, alumni, exam sheet). Baaki jagah galat data ke khatre par poora `refreshAll()` rakha hai.
- `sw.js` asli app-shell cache: index/manifest/icon versioned cache, page network-first 3s timeout phir cache, static stale-while-revalidate, Supabase API kabhi cache nahi.
- `?perf=1` panel: load samay, refreshAll/selective ginati, aakhri refresh samay.

## Section 61 — v2 Phase F desktop layout (19 Dec 2026)
- Badi screen (1024px+): sidebar 248px, header me beech me chaudi search bar (Ctrl+K, wahi purani khoj khulti hai), content 1180px me simta aur beech me, KPI card 3 (1280px+ par 4) column.
- Student profile 1100px+ par do column: baayein chipki patti (photo/naam/chips/quick button), daayein tabs + jankari. Mobile par sab pehle jaisa.
- Rang CSS variables me: hero/chip/card gradient/toast/progress ke hardcoded rang variables hue, dark mode ke alag maan; dastavej (docBox/printArea) safed hi rahenge.
