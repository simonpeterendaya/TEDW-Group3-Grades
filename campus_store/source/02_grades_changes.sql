-- CSELEC1C Course Project (TEDW). Practice data made for this course, not real records.
\set ON_ERROR_STOP on
SET client_min_messages = warning;
-- Change batch for Grades. Run once, AFTER your first full load. Note your watermark first.
-- Late-posted grades, completed INC grades, and approved grade changes.

BEGIN;
DO $$ BEGIN IF EXISTS (SELECT 1 FROM src.grades WHERE updated_at >= '2026-06-08') THEN
  RAISE EXCEPTION 'This file was already applied. Run the 01 source file again to start over.'; END IF; END $$;

COPY src.grades (grade_id, student_id, course_code, section_code, academic_term, final_grade, units, posted_at, encoded_by, updated_at) FROM stdin WITH (FORMAT csv);
G200005,S2022163,CS101,A,2025-2,1.75,3,2026-06-08 10:00:00,FAC130,2026-06-08 10:00:00
G200030,S2024102,LIT201,A,2025-2,2.50,3,2026-06-08 10:04:00,FAC123,2026-06-08 10:04:00
G200037,S2023111,ECO101,D,2025-2,1.00,3,2026-06-08 10:08:00,FAC157,2026-06-08 10:08:00
G200171,S2022120,EE201,A,2025-2,1.75,4,2026-06-08 10:12:00,FAC139,2026-06-08 10:12:00
G200248,S2023124,MATH101,C,2025-2,1.75,3,2026-06-08 10:16:00,FAC121,2026-06-08 10:16:00
G200260,S2025135,CS101,C,2025-2,3.00,3,2026-06-08 10:20:00,FAC134,2026-06-08 10:20:00
G200380,S2022168,ENG102,B,2025-2,2.50,3,2026-06-08 10:24:00,FAC103,2026-06-08 10:24:00
G200413,S2022118,ACC102,A,2025-2,2.00,3,2026-06-08 10:28:00,FAC151,2026-06-08 10:28:00
G200429,S2024202,ACC102,A,2025-2,2.25,3,2026-06-08 10:32:00,FAC117,2026-06-08 10:32:00
G200555,S2023133,CS201,A,2025-2,3.00,3,2026-06-08 10:36:00,FAC118,2026-06-08 10:36:00
G200587,S2024151,ENGR101,A,2025-2,1.25,2,2026-06-08 10:40:00,FAC117,2026-06-08 10:40:00
G200610,S2022116,ENG102,B,2025-2,3.00,3,2026-06-08 10:44:00,FAC140,2026-06-08 10:44:00
G200782,S2025173,PHL101,D,2025-2,2.00,3,2026-06-08 10:48:00,FAC147,2026-06-08 10:48:00
G200786,S2025218,ECO101,D,2025-2,1.25,3,2026-06-08 10:52:00,FAC153,2026-06-08 10:52:00
G200883,S2022139,BIO101,A,2025-2,1.00,4,2026-06-08 10:56:00,FAC155,2026-06-08 10:56:00
G200907,S2024182,PHL101,A,2025-2,2.25,3,2026-06-08 11:00:00,FAC128,2026-06-08 11:00:00
G200964,S2023152,ENG102,B,2025-2,1.50,3,2026-06-08 11:04:00,FAC151,2026-06-08 11:04:00
G201015,S2024192,COM101,C,2025-2,2.50,3,2026-06-08 11:08:00,FAC146,2026-06-08 11:08:00
G201103,S2024175 ,CS202,A,2025-2,5.00,3,2026-06-08 11:12:00,FAC135,2026-06-08 11:12:00
G201136,S2025200,ENG102,C,2025-2,2.25,3,2026-06-08 11:16:00,FAC157,2026-06-08 11:16:00
G201561,S2023196,ENG101,C,2025-2,2.25,3,2026-06-08 11:20:00,FAC147,2026-06-08 11:20:00
G201685,S2024126,HIS101,C,2025-2,1.75,3,2026-06-08 11:24:00,FAC151,2026-06-08 11:24:00
G201703,S2023163,IT201,B,2025-2,2.25,3,2026-06-08 11:28:00,FAC123,2026-06-08 11:28:00
G201779,S2025157,EE201,A,2025-2,2.25,4,2026-06-08 11:32:00,FAC139,2026-06-08 11:32:00
G201872,S2024105,ENG101,C,2025-2,1.00,3,2026-06-08 11:36:00,FAC101,2026-06-08 11:36:00
G201917,S2023158,PHL101,D,2025-2,2.00,3,2026-06-08 11:40:00,FAC119,2026-06-08 11:40:00
G201921,S2024176,HIS101,A,2025-2,2.75,3,2026-06-08 11:44:00,FAC116,2026-06-08 11:44:00
G201939,S2025153,PHL101,B,2025-2,5.00,3,2026-06-08 11:48:00,FAC120,2026-06-08 11:48:00
G201958,S2024115,CS301,A,2025-2,1.75,3,2026-06-08 11:52:00,FAC141,2026-06-08 11:52:00
G202026,S2025172,COM101,A,2025-2,1.75,3,2026-06-08 11:56:00,FAC145,2026-06-08 11:56:00
G202039,S2022117,CS103,B,2025-2,1.00,3,2026-06-08 12:00:00,FAC150,2026-06-08 12:00:00
G202153,S2024200,PHL101,D,2025-2,1.50,3,2026-06-08 12:04:00,FAC126,2026-06-08 12:04:00
G202185,S2022159,ECO101,A,2025-2,2.75,3,2026-06-08 12:08:00,FAC108,2026-06-08 12:08:00
G202280,S2025118,PHL101,A,2025-2,1.25,3,2026-06-08 12:12:00,FAC109,2026-06-08 12:12:00
G202353,S2023154,PHL101,C,2025-2026 2nd Sem,2.50,3,2026-06-08 12:16:00,FAC106,2026-06-08 12:16:00
G202370,S2023109,HIS101,A,2025-2,2.50,3,2026-06-08 12:20:00,FAC145,2026-06-08 12:20:00
G202492,S2023175 ,ENGR201,A,2025-2,1.75,3,2026-06-08 12:24:00,FAC120,2026-06-08 12:24:00
G202551,S2025200,ENGR102,A,AY2025-26 S2,2.50,3,2026-06-08 12:28:00,FAC128,2026-06-08 12:28:00
G202672,S2022160,ECO101,C,2025-2,1.50,3,2026-06-08 12:32:00,FAC147,2026-06-08 12:32:00
G202732,S2023175,ENG101,B,AY2025-26 S2,1.50,3,2026-06-08 12:36:00,FAC124,2026-06-08 12:36:00
G202734,S2023185,ENGR202,A,2025-2,2.00,3,2026-06-08 12:40:00,FAC112,2026-06-08 12:40:00
G202736,S2023124,ENG101,C,2025-2,2.25,3,2026-06-08 12:44:00,FAC134,2026-06-08 12:44:00
G202737,S2023156,MATH101,B,2025-2,1.75,3,2026-06-08 12:48:00,FAC152,2026-06-08 12:48:00
G202775,S2024171,ENG101,B,2025-2,2.00,3,2026-06-08 12:52:00,FAC156,2026-06-08 12:52:00
G202807,S2025199,CS101,A,2025-2,2.75,3,2026-06-08 12:56:00,FAC103,2026-06-08 12:56:00
G202814,S2023199,ENGR101,A,2025-2,1.25,2,2026-06-08 13:00:00,FAC156,2026-06-08 13:00:00
G202837,S2025185,PHL101,C,2025-2,2.75,3,2026-06-08 13:04:00,FAC120,2026-06-08 13:04:00
G202839,S2025194,CS101,C,2025-2,1.25,3,2026-06-08 13:08:00,FAC136,2026-06-08 13:08:00
G203133,S2024112,HIS101,C,2025-2,2.50,3,2026-06-08 13:12:00,FAC104,2026-06-08 13:12:00
G203143,S2024124,ENG102,B,2025-2,2.50,3,2026-06-08 13:16:00,FAC136,2026-06-08 13:16:00
G203210,S2025129,BA101,A,2025-2026 2nd Sem,1.75,3,2026-06-08 13:20:00,FAC149,2026-06-08 13:20:00
G203228,S2022157,CS202,A,2025-2,2.50,3,2026-06-08 13:24:00,FAC120,2026-06-08 13:24:00
G203350,S2023142,ENG101,B,2025-2,2.75,3,2026-06-08 13:28:00,FAC116,2026-06-08 13:28:00
G203422,S2023192,ENG101,A,2025-2,2.25,3,2026-06-08 13:32:00,FAC109,2026-06-08 13:32:00
G203523,S2023142,PHL101,A,2025-2,5.00,3,2026-06-08 13:36:00,FAC112,2026-06-08 13:36:00
G203535,S2024185,PHL101,B,2025-2,2.25,3,2026-06-08 13:40:00,FAC154,2026-06-08 13:40:00
G203750,S2022140,PHL101,B,2025-2,2.25,3,2026-06-08 13:44:00,FAC127,2026-06-08 13:44:00
G203815,S2024155,PHL101,A,2025-2,2.00,3,2026-06-08 13:48:00,FAC138,2026-06-08 13:48:00
G203894,S2025120,CS103,A,2025-2,2.75,3,2026-06-08 13:52:00,FAC146,2026-06-08 13:52:00
G203911,S2023164,CS301,A,2025-2,2.25,3,2026-06-08 13:56:00,FAC143,2026-06-08 13:56:00
G203931,S2024163,ENGR102,A,2025-2,1.75,3,2026-06-08 14:00:00,FAC130,2026-06-08 14:00:00
G203949,s2025116 ,HIS101,D,2025-2,1.50,3,2026-06-08 14:04:00,FAC124,2026-06-08 14:04:00
G204074,S2024105,ECO101,C,2025-2,1.00,3,2026-06-08 14:08:00,FAC135,2026-06-08 14:08:00
\.

UPDATE src.grades SET final_grade = '2.25', updated_at = '2026-06-09 10:00:00' WHERE grade_id = 'G200006';
UPDATE src.grades SET final_grade = '1.75', updated_at = '2026-06-09 10:06:00' WHERE grade_id = 'G200031';
UPDATE src.grades SET final_grade = '2.75', updated_at = '2026-06-09 10:12:00' WHERE grade_id = 'G200043';
UPDATE src.grades SET final_grade = '1.75', updated_at = '2026-06-09 10:18:00' WHERE grade_id = 'G200061';
UPDATE src.grades SET final_grade = '2.50', updated_at = '2026-06-09 10:24:00' WHERE grade_id = 'G200088';
UPDATE src.grades SET final_grade = '3.00', updated_at = '2026-06-09 10:30:00' WHERE grade_id = 'G200092';
UPDATE src.grades SET final_grade = '1.00', updated_at = '2026-06-09 10:36:00' WHERE grade_id = 'G200189';
UPDATE src.grades SET final_grade = '2.50', updated_at = '2026-06-09 10:42:00' WHERE grade_id = 'G200201';
UPDATE src.grades SET final_grade = '2.25', updated_at = '2026-06-09 10:48:00' WHERE grade_id = 'G200240';
UPDATE src.grades SET final_grade = '1.75', updated_at = '2026-06-09 10:54:00' WHERE grade_id = 'G200259';
UPDATE src.grades SET final_grade = '2.50', updated_at = '2026-06-09 11:00:00' WHERE grade_id = 'G200329';
UPDATE src.grades SET final_grade = '2.50', updated_at = '2026-06-09 11:06:00' WHERE grade_id = 'G200331';
UPDATE src.grades SET final_grade = '2.75', updated_at = '2026-06-09 11:12:00' WHERE grade_id = 'G200335';
UPDATE src.grades SET final_grade = '2.25', updated_at = '2026-06-09 11:18:00' WHERE grade_id = 'G200414';
UPDATE src.grades SET final_grade = '2.00', updated_at = '2026-06-09 11:24:00' WHERE grade_id = 'G200490';
UPDATE src.grades SET final_grade = '2.00', updated_at = '2026-06-09 11:30:00' WHERE grade_id = 'G200538';
UPDATE src.grades SET final_grade = '1.75', updated_at = '2026-06-09 11:36:00' WHERE grade_id = 'G200687';
UPDATE src.grades SET final_grade = '2.75', updated_at = '2026-06-09 11:42:00' WHERE grade_id = 'G200688';
UPDATE src.grades SET final_grade = '1.50', updated_at = '2026-06-09 11:48:00' WHERE grade_id = 'G200690';
UPDATE src.grades SET final_grade = '1.75', updated_at = '2026-06-09 11:54:00' WHERE grade_id = 'G200727';
UPDATE src.grades SET final_grade = '1.50', updated_at = '2026-06-09 12:00:00' WHERE grade_id = 'G200750';
UPDATE src.grades SET final_grade = '2.25', updated_at = '2026-06-09 12:06:00' WHERE grade_id = 'G200770';
UPDATE src.grades SET final_grade = '1.00', updated_at = '2026-06-09 12:12:00' WHERE grade_id = 'G200772';
UPDATE src.grades SET final_grade = '5.00', updated_at = '2026-06-09 12:18:00' WHERE grade_id = 'G200787';
UPDATE src.grades SET final_grade = '1.75', updated_at = '2026-06-09 12:24:00' WHERE grade_id = 'G200792';
UPDATE src.grades SET final_grade = '2.75', updated_at = '2026-06-09 12:30:00' WHERE grade_id = 'G200936';
UPDATE src.grades SET final_grade = '2.25', updated_at = '2026-06-09 12:36:00' WHERE grade_id = 'G201040';
UPDATE src.grades SET final_grade = '2.50', updated_at = '2026-06-09 12:42:00' WHERE grade_id = 'G201074';
UPDATE src.grades SET final_grade = '2.75', updated_at = '2026-06-09 12:48:00' WHERE grade_id = 'G201117';
UPDATE src.grades SET final_grade = '1.25', updated_at = '2026-06-09 12:54:00' WHERE grade_id = 'G201189';
UPDATE src.grades SET final_grade = '2.75', updated_at = '2026-06-09 13:00:00' WHERE grade_id = 'G201220';
UPDATE src.grades SET final_grade = '1.00', updated_at = '2026-06-09 13:06:00' WHERE grade_id = 'G201289';
UPDATE src.grades SET final_grade = '2.00', updated_at = '2026-06-09 13:12:00' WHERE grade_id = 'G201306';
UPDATE src.grades SET final_grade = '1.50', updated_at = '2026-06-09 13:18:00' WHERE grade_id = 'G201314';
UPDATE src.grades SET final_grade = '3.00', updated_at = '2026-06-09 13:24:00' WHERE grade_id = 'G201316';
UPDATE src.grades SET final_grade = '2.00', updated_at = '2026-06-09 13:30:00' WHERE grade_id = 'G201360';
UPDATE src.grades SET final_grade = '2.50', updated_at = '2026-06-09 13:36:00' WHERE grade_id = 'G201478';
UPDATE src.grades SET final_grade = '1.75', updated_at = '2026-06-09 13:42:00' WHERE grade_id = 'G201481';
UPDATE src.grades SET final_grade = '5.00', updated_at = '2026-06-09 13:48:00' WHERE grade_id = 'G201506';
UPDATE src.grades SET final_grade = '2.50', updated_at = '2026-06-09 13:54:00' WHERE grade_id = 'G201540';
UPDATE src.grades SET final_grade = '2.00', updated_at = '2026-06-09 14:00:00' WHERE grade_id = 'G201603';
UPDATE src.grades SET final_grade = '2.25', updated_at = '2026-06-09 14:06:00' WHERE grade_id = 'G201655';
UPDATE src.grades SET final_grade = '2.25', updated_at = '2026-06-09 14:12:00' WHERE grade_id = 'G201675';
UPDATE src.grades SET final_grade = '2.00', updated_at = '2026-06-09 14:18:00' WHERE grade_id = 'G201787';
UPDATE src.grades SET final_grade = '2.00', updated_at = '2026-06-09 14:24:00' WHERE grade_id = 'G201793';
UPDATE src.grades SET final_grade = '2.25', updated_at = '2026-06-09 14:30:00' WHERE grade_id = 'G201853';
UPDATE src.grades SET final_grade = '2.25', updated_at = '2026-06-09 14:36:00' WHERE grade_id = 'G201869';
UPDATE src.grades SET final_grade = '2.00', updated_at = '2026-06-09 14:42:00' WHERE grade_id = 'G201889';
UPDATE src.grades SET final_grade = '2.25', updated_at = '2026-06-09 14:48:00' WHERE grade_id = 'G201938';
UPDATE src.grades SET final_grade = '2.00', updated_at = '2026-06-09 14:54:00' WHERE grade_id = 'G201963';
UPDATE src.grades SET final_grade = '1.50', updated_at = '2026-06-09 15:00:00' WHERE grade_id = 'G201966';
UPDATE src.grades SET final_grade = '1.00', updated_at = '2026-06-09 15:06:00' WHERE grade_id = 'G201980';
UPDATE src.grades SET final_grade = '1.75', updated_at = '2026-06-09 15:12:00' WHERE grade_id = 'G201984';
UPDATE src.grades SET final_grade = '1.00', updated_at = '2026-06-09 15:18:00' WHERE grade_id = 'G201986';
UPDATE src.grades SET final_grade = '3.00', updated_at = '2026-06-09 15:24:00' WHERE grade_id = 'G202002';
UPDATE src.grades SET final_grade = '2.25', updated_at = '2026-06-09 15:30:00' WHERE grade_id = 'G202042';
UPDATE src.grades SET final_grade = '2.00', updated_at = '2026-06-09 15:36:00' WHERE grade_id = 'G202115';
UPDATE src.grades SET final_grade = '2.00', updated_at = '2026-06-09 15:42:00' WHERE grade_id = 'G202186';
UPDATE src.grades SET final_grade = '2.25', updated_at = '2026-06-09 15:48:00' WHERE grade_id = 'G202214';
UPDATE src.grades SET final_grade = '1.00', updated_at = '2026-06-09 15:54:00' WHERE grade_id = 'G202255';
UPDATE src.grades SET final_grade = '2.00', updated_at = '2026-06-09 16:00:00' WHERE grade_id = 'G202311';
UPDATE src.grades SET final_grade = '2.00', updated_at = '2026-06-09 16:06:00' WHERE grade_id = 'G202349';
UPDATE src.grades SET final_grade = '1.75', updated_at = '2026-06-09 16:12:00' WHERE grade_id = 'G202363';
UPDATE src.grades SET final_grade = '2.00', updated_at = '2026-06-09 16:18:00' WHERE grade_id = 'G202372';
UPDATE src.grades SET final_grade = '2.25', updated_at = '2026-06-09 16:24:00' WHERE grade_id = 'G202376';
UPDATE src.grades SET final_grade = '2.75', updated_at = '2026-06-09 16:30:00' WHERE grade_id = 'G202398';
UPDATE src.grades SET final_grade = '1.75', updated_at = '2026-06-09 16:36:00' WHERE grade_id = 'G202423';
UPDATE src.grades SET final_grade = '2.50', updated_at = '2026-06-09 16:42:00' WHERE grade_id = 'G202432';
UPDATE src.grades SET final_grade = '2.75', updated_at = '2026-06-09 16:48:00' WHERE grade_id = 'G202478';
UPDATE src.grades SET final_grade = '1.00', updated_at = '2026-06-09 16:54:00' WHERE grade_id = 'G202536';
UPDATE src.grades SET final_grade = '1.50', updated_at = '2026-06-09 17:00:00' WHERE grade_id = 'G202555';
UPDATE src.grades SET final_grade = '2.25', updated_at = '2026-06-09 17:06:00' WHERE grade_id = 'G202617';
UPDATE src.grades SET final_grade = '2.25', updated_at = '2026-06-09 17:12:00' WHERE grade_id = 'G202724';
UPDATE src.grades SET final_grade = '2.75', updated_at = '2026-06-09 17:18:00' WHERE grade_id = 'G202822';
UPDATE src.grades SET final_grade = '1.50', updated_at = '2026-06-09 17:24:00' WHERE grade_id = 'G202829';
UPDATE src.grades SET final_grade = '2.25', updated_at = '2026-06-09 17:30:00' WHERE grade_id = 'G202904';
UPDATE src.grades SET final_grade = '2.75', updated_at = '2026-06-09 17:36:00' WHERE grade_id = 'G202983';
UPDATE src.grades SET final_grade = '2.75', updated_at = '2026-06-09 17:42:00' WHERE grade_id = 'G203018';
UPDATE src.grades SET final_grade = '2.25', updated_at = '2026-06-09 17:48:00' WHERE grade_id = 'G203035';
UPDATE src.grades SET final_grade = '2.25', updated_at = '2026-06-10 10:00:00' WHERE grade_id = 'G203421';
UPDATE src.grades SET final_grade = '1.50', updated_at = '2026-06-10 10:08:00' WHERE grade_id = 'G201622';
UPDATE src.grades SET final_grade = '2.50', updated_at = '2026-06-10 10:16:00' WHERE grade_id = 'G200956';
UPDATE src.grades SET final_grade = '1.50', updated_at = '2026-06-10 10:24:00' WHERE grade_id = 'G202259';
UPDATE src.grades SET final_grade = '1.00', updated_at = '2026-06-10 10:32:00' WHERE grade_id = 'G200962';
UPDATE src.grades SET final_grade = '1.75', updated_at = '2026-06-10 10:40:00' WHERE grade_id = 'G203633';
UPDATE src.grades SET final_grade = '1.75', updated_at = '2026-06-10 10:48:00' WHERE grade_id = 'G201088';
UPDATE src.grades SET final_grade = '2.25', updated_at = '2026-06-10 10:56:00' WHERE grade_id = 'G201417';
UPDATE src.grades SET final_grade = '1.50', updated_at = '2026-06-10 11:04:00' WHERE grade_id = 'G201161';
UPDATE src.grades SET final_grade = '1.50', updated_at = '2026-06-10 11:12:00' WHERE grade_id = 'G202473';
UPDATE src.grades SET final_grade = '1.00', updated_at = '2026-06-10 11:20:00' WHERE grade_id = 'G203648';
UPDATE src.grades SET final_grade = '2.75', updated_at = '2026-06-10 11:28:00' WHERE grade_id = 'G200345';
UPDATE src.grades SET final_grade = '2.00', updated_at = '2026-06-10 11:36:00' WHERE grade_id = 'G200322';
UPDATE src.grades SET final_grade = '2.25', updated_at = '2026-06-10 11:44:00' WHERE grade_id = 'G201255';
COMMIT;
\echo 'Change batch applied.'
