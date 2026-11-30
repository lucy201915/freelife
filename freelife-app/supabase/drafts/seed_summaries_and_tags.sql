-- DRAFT FOR OWNER REVIEW ONLY.
-- Do not put this file in supabase/migrations/.
-- Do not run it until Lucy has approved the wording.
-- It does not delete rows, change prices, tiers, billing, RLS, or orders.
-- Safe to re-run: every statement is an UPDATE matched by the seeded id.
-- Requires the columns added in 20261124120000 (summary, subcategory, search_tags).
-- The new publish-guard migration is not required for these updates.

begin;

-- 1. 品牌社群經營健檢・90 分鐘策略諮詢（吳沛慈 / 行銷公關）
-- Closest recommended tags: the offer is a social-strategy consult, not ongoing代操.
update public.services
   set subcategory = '社群經營',
       search_tags = '["社群代操與短影音","廣告投放與 SEO"]'::jsonb
 where id = 'a0000000-0000-4000-8000-000000000001';

update public.service_packages set summary = '90 分鐘線上諮詢，附約 6 頁現況摘要與接下來 4 週的內容節奏。'
 where id = 'b0000000-0000-4000-8000-000000000011';
update public.service_packages set summary = '完整健檢報告、帳號與轉換漏斗盤點，加上 8 週內容月曆與一次修訂會議。'
 where id = 'b0000000-0000-4000-8000-000000000012';
update public.service_packages set summary = '含標準方案全部項目，另加投放建議、90 分鐘團隊工作坊與兩週後追蹤會議。'
 where id = 'b0000000-0000-4000-8000-000000000013';

-- 2. 新創品牌識別設計包（林可恩 / 品牌設計）
update public.services
   set subcategory = '品牌識別',
       search_tags = '["品牌識別與平面設計","簡報與募資 Pitch Deck"]'::jsonb
 where id = 'a0000000-0000-4000-8000-000000000002';

update public.service_packages set summary = '品牌定位摘要、一組精修標誌，以及基本色彩與字體規範。'
 where id = 'b0000000-0000-4000-8000-000000000021';
update public.service_packages set summary = '品牌工作坊與 2–3 組方向，完成識別規範、名片與社群應用檔。'
 where id = 'b0000000-0000-4000-8000-000000000022';
update public.service_packages set summary = '含標準方案，並延伸簡報封面、包裝應用、使用說明與一次印刷檔校對。'
 where id = 'b0000000-0000-4000-8000-000000000023';

-- 3. B2B 開發信與潛在客戶名單建置（吳沛慈 / B2B 業務開發）
update public.services
   set subcategory = '名單建置',
       search_tags = '["B2B 開發與名單建置"]'::jsonb
 where id = 'a0000000-0000-4000-8000-000000000003';

update public.service_packages set summary = '確認理想客戶輪廓，交付 50 筆合格名單與一組開發信。'
 where id = 'b0000000-0000-4000-8000-000000000031';
update public.service_packages set summary = '120 筆合格名單、開發信與兩封追蹤信，附 A/B 主旨與 CRM 匯入格式。'
 where id = 'b0000000-0000-4000-8000-000000000032';
update public.service_packages set summary = '200 筆合格名單、完整腳本節奏、指標追蹤表與 30 分鐘交接會議。'
 where id = 'b0000000-0000-4000-8000-000000000033';

-- 4. 一頁式品牌形象網站建置（陳子謙 / 網站與數位開發）
update public.services
   set subcategory = '形象網站',
       search_tags = '["網站與一頁式建置","廣告投放與 SEO"]'::jsonb
 where id = 'a0000000-0000-4000-8000-000000000004';

update public.service_packages set summary = '一頁式響應式網站，排版既有文案並串接聯絡表單。'
 where id = 'b0000000-0000-4000-8000-000000000041';
update public.service_packages set summary = '客製版面與微互動，協助案例文案、基本分析，並含上線後兩週微調。'
 where id = 'b0000000-0000-4000-8000-000000000042';
update public.service_packages set summary = '含標準方案，預留多語系、做基礎 SEO，並交付原始碼與部署文件。'
 where id = 'b0000000-0000-4000-8000-000000000043';

-- 5. 新聞稿撰寫與媒體發佈建議（張書維 / 內容與文案）
update public.services
   set subcategory = '新聞稿',
       search_tags = '["新聞稿與商業文案"]'::jsonb
 where id = 'a0000000-0000-4000-8000-000000000005';

update public.service_packages set summary = '一則可直接發出的新聞稿，附兩組標題導言與一次修訂。'
 where id = 'b0000000-0000-4000-8000-000000000051';
update public.service_packages set summary = '新聞稿與 FAQ、建議媒體名單、發佈節奏，以及兩次修訂。'
 where id = 'b0000000-0000-4000-8000-000000000052';
update public.service_packages set summary = '含標準方案，另附創辦人問答稿、社群貼文摘要與發佈當週應答建議。'
 where id = 'b0000000-0000-4000-8000-000000000053';

commit;
