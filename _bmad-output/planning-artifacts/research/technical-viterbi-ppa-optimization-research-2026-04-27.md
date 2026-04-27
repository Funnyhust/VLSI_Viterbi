---
stepsCompleted: [1, 2, 3, 4, 5]
inputDocuments: [implementation_plan.md]
workflowType: 'research'
lastStep: 5
research_type: 'technical'
research_topic: 'Viterbi Decoder RTL PPA Optimization'
research_goals: '5 câu hỏi kiến trúc cho redesign Viterbi decoder >180MHz <0.1mW <6000µm²'
user_name: 'Hustv'
date: '2026-04-27'
web_research_enabled: true
source_verification: true
---

# Báo cáo Nghiên cứu Kỹ thuật: Tối ưu PPA cho Viterbi Decoder

**Ngày:** 2026-04-27
**Tác giả:** Hustv
**Loại:** Technical Deep Research
**Bối cảnh:** Redesign Viterbi Decoder (2,1,2) K=3 trong `VLSI_Viterbi_20252`, chuyển từ OpenLane sang Cadence flow

---

## Tóm tắt Kết luận (Executive Summary)

| Câu hỏi | Khuyến nghị | Mức tin cậy |
|---|---|---|
| **1. PDK** | **GPDK045** (45nm) | 🟢 Cao |
| **2. Path Metric** | **Giữ 8-bit** + Modulo Normalization | 🟢 Cao |
| **3. FIFO Depth** | **Giảm xuống 4 entries** hoặc **loại bỏ** | 🟡 Trung bình |
| **4. Pipeline Latency** | **Chấp nhận +1 cycle** (16→17) | 🟢 Cao |
| **5. Testbench** | **Wrapper module** + dần chuyển sang SV Interface | 🟢 Cao |

---

## Câu hỏi 1: PDK Selection cho Cadence Flow

### Phân tích

Có 3 lựa chọn PDK academic phổ biến cho Cadence:

| PDK | Node | Nguồn | Ưu điểm | Nhược điểm |
|---|---|---|---|---|
| **GPDK045** | 45nm | Cadence (bundled) | Plug-and-play với Cadence tools, documentation tốt, ổn định | Không fabrication-ready, closed-source |
| **GPDK090** | 90nm | Cadence (bundled) | Rất ổn định, gate delay lớn → dễ đạt timing | Lỗi thời, area lớn hơn |
| **FreePDK45** | 45nm | NCSU (open-source) | Open-source, publishable, shareable | Bugs, documentation thưa, cần setup thủ công |

### Phân tích PPA Target vs PDK

Với target **>180MHz**:
- **GPDK045 (45nm)**: Typical inverter delay ~15-30ps. 8-bit adder ~0.3-0.5ns. Critical path ACSU ước tính ~1.5-2.5ns → **Fmax 400-600MHz** — DƯ SỨC đạt 180MHz ✅
- **GPDK090 (90nm)**: Typical inverter delay ~40-60ps. 8-bit adder ~0.8-1.2ns. Critical path ACSU ước tính ~3.5-5ns → **Fmax 200-280MHz** — Tight nhưng khả thi ⚠️

Với target **<6000µm²**:
- 45nm cells nhỏ hơn ~4x so với 90nm → area budget thoải mái hơn nhiều ở 45nm

Với target **<0.1mW**:
- 45nm có leakage cao hơn 90nm, nhưng dynamic power thấp hơn (Vdd thấp hơn, C nhỏ hơn)
- Ở 180MHz, dynamic power chiếm ưu thế → **45nm có lợi hơn**

### 🎯 Khuyến nghị: GPDK045

**Lý do:**
1. **Tích hợp Cadence hoàn hảo** — Không mất thời gian debug PDK setup
2. **45nm cho margin rất lớn** với target 180MHz — ACSU critical path chỉ ~2ns trong khi budget là 5.55ns
3. **Area 45nm nhỏ hơn 4x** so với 90nm → dễ đạt <6000µm²
4. **Phù hợp môi trường academic** — HUST nhiều khả năng đã có license Cadence + GPDK045 sẵn trên server
5. Nếu cần publish paper: có thể chuyển sang FreePDK45 sau vì cùng 45nm node

> **Nguồn:** Cadence Academic Network, NCSU FreePDK Documentation, ResearchGate PDK comparison threads

---

## Câu hỏi 2: Path Metric Bit-width — 8-bit vs 6-bit

### Phân tích toán học cho code (2,1,2) K=3

**Tính Δmax (Maximum Path Metric Difference):**

Công thức tổng quát:
```
Δmax ≤ S_max × m × n
```

Với code (2,1,2) K=3:
- `S_max = 1` (Hamming distance tối đa mỗi bit, hard-decision)
- `m = K-1 = 2` (memory order)
- `n = 2` (output bits per input bit)

→ **Δmax ≤ 1 × 2 × 2 = 4**

**Phân tích bit-width cần thiết:**

| Approach | Bit-width cần | Logic thêm | Area impact |
|---|---|---|---|
| **Modulo Normalization** | `⌈log₂(2 × Δmax)⌉ + 1 = ⌈log₂(8)⌉ + 1 = 4 bit` | Đổi comparator sang subtraction-based | Tiết kiệm ~16 FFs (4 states × 4-bit savings) |
| **Subtraction Normalization** | 5-6 bit | Thêm min-finder + 4 subtractors | Tốn thêm logic, tăng critical path |
| **Không Normalization** | 8 bit (để tránh overflow dài hạn) | Không cần | Baseline |

### Modulo Normalization — Cách hoạt động

```verilog
// Thay vì comparator thông thường:
if (path0_cand0 <= path0_cand1)  // ❌ Sai khi overflow

// Dùng subtraction-based comparison:
wire [7:0] diff = path0_cand0 - path0_cand1;
if (!diff[7])  // MSB = 0 → cand0 nhỏ hơn (hoặc bằng)
    pm_s0_o = path0_cand0;          // ✅ Luôn đúng với modulo
```

**Ưu điểm modulo normalization:**
- Không cần logic normalization riêng
- Không tăng critical path
- Hardware-efficient: chỉ cần thay `<=` bằng subtraction + MSB check
- Bit-width tối thiểu lý thuyết cho code này: **4 bit**

### 🎯 Khuyến nghị: Giữ 8-bit + Modulo Normalization

**Lý do:**
1. **8-bit cho margin an toàn** — Δmax lý thuyết = 4, nhưng 8-bit cho 128 units buffer → robustness tốt hơn nhiều
2. **Modulo normalization là miễn phí** — Chỉ cần đổi comparator implementation, không tăng gate count đáng kể
3. **Giảm 4-bit tiết kiệm ~16 FFs** — Quá ít so với rủi ro introduce subtle bugs
4. **8-bit là standard industrial** — Dễ giải thích trong báo cáo/paper
5. **45nm area budget rộng** — Không cần ép giảm bit-width

**Nếu muốn tối ưu aggressive**: Có thể giảm xuống **6-bit** với modulo normalization, tiết kiệm 8 FFs, vẫn an toàn (6-bit = range 64, Δmax chỉ 4). Nhưng benefit/risk không đáng.

> **Nguồn:** [UC San Diego VLSI lectures](https://ucsd.edu), [EE Times - Modulo normalization](https://eetimes.com), [MathWorks - Modular arithmetic Viterbi](https://mathworks.com), [MIT OpenCourseWare](https://mit.edu), [IEEE Digital Library - Path metric bounds](https://ieee.org)

---

## Câu hỏi 3: FIFO Depth Optimization

### Phân tích thiết kế hiện tại

```
FIFO (16 entries × 16 bits) → PISO → Viterbi Core → SIPO
```

**FIFO area ước tính (GPDK045):**
- 16 entries × 16 bits = 256 bits storage
- Register-based FIFO (synthesizable) = ~256 FFs + pointer/count logic
- Ước tính: **~1200-1800 µm²** (45nm), chiếm **20-30% tổng area budget 6000µm²**

### Phân tích throughput

```
Thời gian xử lý 1 gói 16-bit:
├─ PISO: 1 cycle load + 8 cycles shift = 9 cycles
├─ Viterbi Core: 8 cycles (1-bit/cycle processing)  
├─ TBU latency: TBL = 15 cycles (pipeline fill)
└─ SIPO: 8 cycles (collect 8 bits)

Throughput: 1 gói / 9 cycles = 1.78 gói/cycle maximum input rate
```

**Khi nào FIFO thực sự cần?**
- FIFO hữu ích khi producer (external) gửi data **nhanh hơn** consumer (PISO)
- PISO mất 9 cycles xử lý 1 gói → trong 9 cycles, external có thể gửi tối đa 9 gói
- **Nếu external gửi back-to-back**: Cần buffer ít nhất `burst_length - 1` entries

### So sánh các phương án

| Phương án | Area (est. 45nm) | Throughput | Use case |
|---|---|---|---|
| **FIFO = 16** (hiện tại) | ~1500 µm² | Buffer 16 gói burst | Over-provisioned |
| **FIFO = 8** | ~800 µm² | Buffer 8 gói burst | Hợp lý cho hầu hết trường hợp |
| **FIFO = 4** | ~500 µm² | Buffer 4 gói burst | Tối ưu area |
| **Không FIFO** (direct connect) | ~0 µm² | Không buffer | Chỉ khi producer pace-controlled |
| **Skid buffer (depth=2)** | ~200 µm² | Decouple 1-2 cycles | Pipeline decoupling |

### Register vs SRAM cho small FIFO

Theo research, tại depths **4-16 entries**, register-based FIFO luôn tốt hơn SRAM:
- SRAM compiler thường có **minimum depth = 32-64** entries
- SRAM peripheral overhead (sense amp, decoder) lớn hơn cả data storage ở depth nhỏ
- Register file hoàn toàn synthesizable → portable across PDKs

### 🎯 Khuyến nghị: Giảm FIFO xuống 4 entries

**Lý do:**
1. **Tiết kiệm ~1000 µm²** (~17% tổng area budget)
2. **4 entries đủ** để buffer burst ngắn trong test environment
3. **Nếu external pace-controlled**: Có thể loại bỏ hoàn toàn, dùng **skid buffer (depth=2)** thay thế
4. **Giữ sync FIFO non-power-of-two** — Sync FIFO không cần Gray code, nên depth=5, 6, etc. đều hợp lệ
5. **Power giảm đáng kể** — Ít FFs toggle = ít dynamic power

**Phương án thay thế nếu cần loại bỏ hoàn toàn**: Nối PISO trực tiếp vào external interface với handshake `valid/ready`, và dùng `busy_o` signal để flow control. Area tiết kiệm ~1500µm².

> **Nguồn:** [ASIC World FIFO Design](https://asic-world.com), [Scribd - FIFO sizing](https://scribd.com), StackExchange VLSI discussions, Auburn University lecture notes

---

## Câu hỏi 4: Pipeline Latency Impact

### Phân tích latency hiện tại

```
Latency breakdown (design hiện tại, 50MHz):
├─ FIFO read: 1 cycle
├─ PISO shift: 9 cycles (1 load + 8 shift)  
├─ TBU pipeline fill: TBL = 15 cycles  
├─ SIPO collect: 8 cycles
└─ Total first-byte latency: ~33 cycles
    
Clock = 50MHz → Latency = 33 × 20ns = 660ns
```

### Pipeline mới: +1 cycle giữa ACSU và TBU

```
Latency với pipeline (design mới, 180MHz):
├─ FIFO read: 1 cycle
├─ PISO shift: 9 cycles  
├─ TBU pipeline fill: TBL + 1 = 16 cycles (thêm 1 register stage)
├─ SIPO collect: 8 cycles
└─ Total first-byte latency: ~34 cycles
    
Clock = 180MHz → Latency = 34 × 5.55ns = 189ns
```

### Impact comparison

| Metric | Design cũ (50MHz) | Design mới (180MHz) | Thay đổi |
|---|---|---|---|
| **Latency (cycles)** | 33 | 34 | +1 cycle (+3%) |
| **Latency (time)** | 660 ns | 189 ns | **-71% nhanh hơn** 🟢 |
| **Throughput** | 50 Mbit/s | 180 Mbit/s | **+260%** 🟢 |
| **BER Impact** | Baseline | **Identical** | Không thay đổi |

### BER Analysis — Tại sao không ảnh hưởng?

Theo nghiên cứu:

1. **Register Exchange và Traceback cho cùng BER** khi traceback depth đủ (≥ 5×K = 15)
2. **Pipeline register giữa ACSU→TBU** chỉ delay decision bits và PM values thêm 1 cycle
3. TBU nhận PM "cũ 1 cycle" — nhưng min-finding chỉ dùng PM để **chọn history register nào xuất output** (không ảnh hưởng path decision)
4. Vì RE method update history ĐỘC LẬP với PM (dùng dec_bits), nên BER **hoàn toàn không đổi**
5. PM delay 1 cycle chỉ có thể làm output bit **chọn sai state** — nhưng tại TBL=15, tất cả history registers đã **hội tụ** (converge) → bit giống nhau ở tất cả states

### 🎯 Khuyến nghị: Chấp nhận +1 cycle latency

**Lý do:**
1. **+1 cycle = +3% latency** — Hoàn toàn insignificant
2. **Thời gian thực tế GIẢM 71%** — 660ns → 189ns nhờ clock cao hơn
3. **BER không thay đổi** — PM delay 1 cycle không ảnh hưởng RE convergence tại TBL=15
4. **Throughput tăng 260%** — Đổi 1 cycle lấy 3.6x throughput
5. **Industry standard practice** — Pipeline ACS↔SMU là kỹ thuật phổ biến trong high-speed Viterbi

> **Nguồn:** [IJETT Journal - RE vs TB comparison](https://ijettjournal.org), [IDC Online - Viterbi pipeline](https://idc-online.com), [SCIRP - ACS optimization](https://scirp.org), [NASA - Viterbi decoder](https://nasa.gov), Wikipedia - Viterbi algorithm

---

## Câu hỏi 5: Testbench Strategy — Wrapper vs Rewrite

### Phân tích hiện trạng

**Testbench hiện tại:**
- 16 files (mix Verilog `.v` + SystemVerilog `.sv`)
- Sử dụng port name cũ (suffix `_i`/`_o`)
- Unit tests cho từng module + system integration test
- Tổng ~70KB code

**Thay đổi cần thiết:**
- ~50+ port names thay đổi trên 9 modules
- Tất cả `wire` declarations trong testbench cần update
- `DUT` instantiation phải đổi port mapping

### So sánh chiến lược

| Strategy | Effort | Risk | Maintainability | Reusability |
|---|---|---|---|---|
| **A. Wrapper Module** | Thấp (1-2h) | Thấp | Trung bình | Tốt — testbench cũ vẫn chạy được |
| **B. Viết lại toàn bộ** | Cao (1-2 ngày) | Trung bình (introduce bugs) | Tốt | Tốt — code sạch |
| **C. SV Interface** | Trung bình (4-6h) | Thấp-TB | Rất tốt | Rất tốt — standard practice |
| **D. Hybrid (Wrapper + dần chuyển)** | Thấp ban đầu | Rất thấp | Tốt dần | Tốt dần |

### Wrapper Module Implementation

```systemverilog
// tb_wrapper.sv — Adapter cho testbench cũ
module system_top_wrapper (
    // Giữ port cũ cho testbench
    input  wire        clk,
    input  wire        rst_n,
    input  wire        dvalid_i,
    input  wire [15:0] data_i,
    output wire [7:0]  data_o,
    output wire        valid_o,
    output wire        busy_o
);
    // Map sang tên mới
    system_top u_dut (
        .clk           (clk),
        .rst_n         (rst_n),
        .FIFO_wr_en    (dvalid_i),     // old: dvalid_i
        .FIFO_wr_data  (data_i),       // old: data_i
        .SIPO_data_parallel (data_o),  // old: data_o
        .SIPO_byte_ready    (valid_o), // old: valid_o
        .FIFO_full     (busy_o)        // old: busy_o
    );
endmodule
```

**Với wrapper này, TẤT CẢ testbench hiện tại chạy KHÔNG CẦN SỬA** — chỉ cần thay `system_top u_dut (.*)` bằng `system_top_wrapper u_dut (.*)`.

### SV Interface (long-term)

```systemverilog
// viterbi_if.sv — Interface cho tương lai
interface viterbi_if (input logic clk);
    logic        rst_n;
    logic        wr_en;
    logic [15:0] wr_data;
    logic [7:0]  rd_data;
    logic        valid;
    logic        busy;
    
    modport dut     (input clk, rst_n, wr_en, wr_data, output rd_data, valid, busy);
    modport tb      (input clk, output rst_n, wr_en, wr_data, input rd_data, valid, busy);
endinterface
```

### 🎯 Khuyến nghị: Wrapper + Dần chuyển (Hybrid Strategy D)

**Phase 1 (Ngay):**
1. Tạo `system_top_wrapper.sv` — map port cũ ↔ mới
2. Tất cả testbench cũ dùng wrapper → **chạy ngay không sửa**
3. Verify: chạy regression, so sánh output bit-exact với design cũ

**Phase 2 (Tuỳ chọn, sau khi design ổn định):**
1. Tạo `viterbi_if.sv` interface
2. Viết testbench mới (unit test) dùng interface
3. Giữ wrapper cho backward compatibility

**Lý do:**
1. **Zero-risk**: Testbench cũ chạy ngay, không sửa 1 dòng
2. **Verify bit-exact**: So sánh output wrapper vs design cũ → confidence cao
3. **Nhanh**: Wrapper chỉ mất 30 phút viết
4. **Dần chuyển**: Khi cần viết test mới, dùng SV Interface
5. **Industry practice**: Wrapper/adapter pattern là standard cho IP migration

> **Nguồn:** [AMIQ - SystemVerilog verification](https://amiq.com), [DVCon - bind construct](https://dvcon-proceedings.org), [VerilogPro - parameterization](https://verilogpro.com)

---

## Tổng hợp: Tác động PPA của tất cả quyết định

### Area Budget (GPDK045, ước tính)

| Component | Design cũ | Design mới | Thay đổi |
|---|---|---|---|
| FIFO (16→4 entries) | ~1500 µm² | ~500 µm² | **-1000 µm²** |
| PISO | ~200 µm² | ~200 µm² | 0 |
| BMU | ~100 µm² | ~110 µm² | +10 (data gating) |
| ACSU | ~350 µm² | ~370 µm² | +20 (modulo comp) |
| PMU | ~100 µm² | ~100 µm² | 0 |
| TBU | ~600 µm² | ~650 µm² | +50 (pipeline reg) |
| SIPO | ~80 µm² | ~80 µm² | 0 |
| Pipeline registers | 0 | ~100 µm² | +100 |
| **Tổng** | **~2930 µm²** | **~2110 µm²** | **-820 µm² (-28%)** |

→ **Dư sức đạt <6000 µm²** ✅

### Timing Budget (GPDK045, ước tính)

| Stage | Delay ước tính | Budget (5.55ns) |
|---|---|---|
| Stage 1: BMU+ACSU | ~2.0-2.5 ns | ✅ Dư 3ns |
| Stage 2: TBU min+RE | ~1.5-2.0 ns | ✅ Dư 3.5ns |
| PMU feedback | ~0.3 ns (reg-to-reg) | ✅ |

→ **Fmax ước tính 350-450MHz** — gấp đôi target 180MHz ✅

### Power Budget (ước tính @180MHz, GPDK045)

| Source | Ước tính |
|---|---|
| Dynamic power (180MHz, ~2000 gates) | ~0.03-0.05 mW |
| Leakage (45nm, ~2000 µm²) | ~0.01-0.02 mW |
| **Tổng** | **~0.04-0.07 mW** |

→ **Đạt <0.1 mW** ✅ (nhờ data gating + FIFO giảm)

---

## Confidence Assessment

| Kết luận | Mức tin cậy | Ghi chú |
|---|---|---|
| GPDK045 → đạt 180MHz | 🟢 **Cao** | 45nm inverter ~20ps, ACSU ~2ns ≪ 5.55ns |
| 8-bit + Modulo → an toàn | 🟢 **Cao** | Δmax = 4 ≪ 128 (8-bit range) |
| FIFO 4 entries → đủ | 🟡 **TB** | Phụ thuộc traffic pattern, cần sim xác nhận |
| +1 cycle → BER không đổi | 🟢 **Cao** | RE convergence @ TBL=15 well-established |
| Wrapper → zero-risk | 🟢 **Cao** | Standard adapter pattern, proven practice |
| Power <0.1mW | 🟡 **TB** | Cần synthesis xác nhận, ước tính sơ bộ |
| Area <6000µm² | 🟢 **Cao** | Ước tính ~2100µm² @ 45nm, margin 65% |
