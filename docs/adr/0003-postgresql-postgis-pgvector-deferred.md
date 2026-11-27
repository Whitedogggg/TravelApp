# PostgreSQL + PostGIS; pgvector + Redis deferred

Context: Vietnam-wide `Place`, lọc toạ độ/bán kính/gom cụm, `ReviewChunk` semantic, cache. Chọn **PostgreSQL + PostGIS** (GIST toạ độ, index lọc, pooling). **pgvector** chỉ bật khi có query semantic thật cần; **Redis** cache chỉ khi có workload đo được; không mặc định thêm hai thứ này. Hard to reverse db + real trade-off; không surprising-full-stack.
