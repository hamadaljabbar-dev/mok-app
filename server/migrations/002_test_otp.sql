-- وضع تجربة الدخول: الرمز يرجع بالرد بدل ما ينرسل. يتشغل ويطفى من لوحة النقاط.
alter table loy_settings add column if not exists test_otp boolean not null default false;
