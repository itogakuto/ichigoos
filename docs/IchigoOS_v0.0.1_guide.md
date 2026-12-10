# IchigoOS v0.0.1 開発・コード解説

## 1. 目的とハードウェア

IchigoJam R 上で自作OSを開発し、将来的にDOOMを移植する。最初の目標はUART経由で `Hello, IchigoOS!` を表示すること。

| 項目 | 仕様 |
|---|---|
| CPU | GD32VF103CBT6 / RV32IMAC |
| 最大クロック | 108 MHz |
| Flash | 128 KiB（0x08000000〜0x0801FFFF） |
| RAM | 32 KiB（0x20000000〜0x20007FFF） |

今回はOSに依存せずハードウェアを直接操作するベアメタル開発を行う。

```text
電源ON → start.S → kernel_main() → UART → Macのターミナル
```

## 2. boot/start.S — CPUの起動処理

```asm
.section .text.init
.global _start
_start:
    la sp, _stack_top
    la t0, trap_handler
    csrw mtvec, t0
    call kernel_main
halt:
    j halt
.balign 4
trap_handler:
    j trap_handler
```

| コード | 意味 |
|---|---|
| `.section .text.init` | 起動コード用セクションを指定する |
| `.global _start` | 開始ラベルを外部から参照可能にする |
| `la sp, _stack_top` | スタックポインタにRAM末尾のアドレスを設定する |
| `la t0, trap_handler` | 例外処理先のアドレスを一時レジスタに入れる |
| `csrw mtvec, t0` | CPUのトラップ処理先を設定する |
| `call kernel_main` | C言語のカーネルを呼び出す |
| `j halt` | 自分自身へジャンプし続ける |
| `.balign 4` | 次の配置位置を4バイト境界に揃える |

`la` と `call` は疑似命令。CSRはCPUの動作を制御する特殊レジスタ。スタックは関数の戻り先や一時変数などを保存し、高位アドレスから低位アドレスへ伸びる。

```text
0x20008000  ← 初期SP（RAMの直後）
             スタック ↓
             空きRAM
             グローバル変数など
0x20000000  ← RAM先頭
```

現在の例外処理は無限ループのみ。GD32VF103固有のECLIC設定やトラップベースのアラインメント要件は実機書き込み前に確認する。

## 3. kernel/main.c — UARTドライバーとカーネル

```c
#include <stdint.h>
#define REG32(addr) (*(volatile uint32_t *)(addr))
#define RCU_APB2EN REG32(0x40021018)
#define GPIOA_CTL1 REG32(0x40010804)
#define USART_STAT REG32(0x40013800)
#define USART_DATA REG32(0x40013804)
#define USART_BAUD REG32(0x40013808)
#define USART_CTL0 REG32(0x4001380C)

static void uart_init(void)
{
    RCU_APB2EN |= (1 << 2) | (1 << 14);
    GPIOA_CTL1 &= ~(0xF << 4);
    GPIOA_CTL1 |= (0xB << 4);
    USART_BAUD = 69;
    USART_CTL0 = (1 << 13) | (1 << 3);
}

static void putchar_uart(char c)
{
    while (!(USART_STAT & (1 << 7)));
    USART_DATA = c;
}

static void print(const char *s)
{
    while (*s)
        putchar_uart(*s++);
}

void kernel_main(void)
{
    uart_init();
    print("\r\n");
    print("IchigoOS v0.0.1\r\n");
    print("Booting...\r\n");
    print("Kernel initialized.\r\n");
    print("Hello, IchigoOS!\r\n");
    while (1) {
        __asm__ volatile("nop");
    }
}
```

### 3.1 メモリマップドI/O（MMIO）

`REG32(addr)` は指定アドレスを32ビット整数へのポインタとして扱い、その内容にアクセスする。`volatile` は必要なレジスタアクセスがコンパイラによって省略されないようにする。`stdint.h` は `uint8_t`、`uint16_t`、`uint32_t` などの固定幅整数型を提供する。

| レジスタ | 役割 |
|---|---|
| RCU_APB2EN | 周辺機器のクロック供給 |
| GPIOA_CTL1 | GPIOAのピン設定 |
| USART_STAT | UARTの状態 |
| USART_DATA | 送受信データ |
| USART_BAUD | 通信速度 |
| USART_CTL0 | UARTの制御 |

### 3.2 ビット演算とUART初期化

- `1 << 2` は4、`1 << 14` は16384。ORすると16388（0x4004）。GPIOAとUSART0のクロックを有効にする。
- `|=` は指定ビットを1にし、`&= ~` は指定ビットを0にする。他のビットを維持できる。
- `0xF << 4` はPA9に対応する4ビットのマスク。クリア後に `0xB << 4` を設定し、代替機能のプッシュプル出力（最大50MHz設定）とする。
- `USART_BAUD = 69` は周辺機器クロック8MHzを仮定した115200bps設定。8000000 / 115200 ≒ 69.44。実際は約115942bps。
- `USART_CTL0` のビット13はUSART有効化、ビット3は送信有効化。受信は未実装。

### 3.3 文字送信とポーリング

`putchar_uart()` は状態レジスタのビット7（送信データレジスタが空）を繰り返し確認してからデータを書き込む。この方式をポーリングという。ASCIIの65を書けば `A` が送信される。

`print()` は文字列を1文字ずつ送信する。`*s++` は現在の文字を取得し、ポインタを次へ進める。終端のヌル文字 `\0` で停止する。

`kernel_main()` はUARTを初期化して起動メッセージを表示する。`\r` は行頭復帰、`\n` は改行。`nop` は何もしないCPU命令で、最後の無限ループはプログラムの終了を防ぐ。

## 4. linker.ld — メモリ配置

```ld
OUTPUT_ARCH(riscv)
ENTRY(_start)
MEMORY
{
    FLASH (rx)  : ORIGIN = 0x08000000, LENGTH = 128K
    RAM   (rwx) : ORIGIN = 0x20000000, LENGTH = 32K
}
_stack_top = ORIGIN(RAM) + LENGTH(RAM);
SECTIONS
{
    .text :
    {
        KEEP(*(.text.init))
        *(.text*)
        *(.rodata*)
    } > FLASH
    .data :
    {
        *(.data*)
        *(.sdata*)
    } > RAM AT > FLASH
    .bss (NOLOAD) :
    {
        *(.bss*)
        *(.sbss*)
        *(COMMON)
    } > RAM
}
```

`OUTPUT_ARCH` は対象CPU、`ENTRY` はELFのエントリーポイント。実際の起動にはFlash先頭の配置も重要。`ORIGIN` は開始アドレス、`LENGTH` は容量。`r/w/x` はリンカの領域属性で、CPUのアクセス権を直接設定するものではない。

| セクション | 内容 | 配置 |
|---|---|---|
| .text.init | 起動コード | Flash |
| .text | 機械語 | Flash |
| .rodata | 文字列などの定数 | Flash |
| .data | 初期値のある変数 | RAM（初期値はFlash） |
| .bss | ゼロ初期化する変数 | RAM |

`KEEP` は不要セクション削除時にも起動コードを保持する。`AT > FLASH` はロード時の初期値をFlashに置く指定。`NOLOAD` はロード対象のデータを持たない領域を指定する。

**注意:** 現在の起動コードは `.data` のコピーと `.bss` のゼロ初期化を実装していない。今後グローバル変数を使う前に追加する。

## 5. Makefile — ビルドの自動化

```makefile
CC = riscv64-elf-gcc
OBJCOPY = riscv64-elf-objcopy
SIZE = riscv64-elf-size
CFLAGS = -march=rv32imac_zicsr -mabi=ilp32
CFLAGS += -Os -ffreestanding -fno-builtin
CFLAGS += -msmall-data-limit=0 -mno-relax
.RECIPEPREFIX := >
all:
>mkdir -p build
>$(CC) $(CFLAGS) -nostdlib -T linker.ld boot/start.S kernel/main.c -o build/ichigoos.elf
>$(OBJCOPY) -O binary build/ichigoos.elf build/ichigoos.bin
>$(SIZE) build/ichigoos.elf
clean:
>rm -rf build
```

| オプション | 意味 |
|---|---|
| -march=rv32imac_zicsr | RV32、整数演算、乗除算、アトミック、圧縮命令、CSR操作 |
| -mabi=ilp32 | int、long、ポインタが32ビットのABI |
| -Os | サイズ重視の最適化 |
| -ffreestanding | 通常のOSや標準実行環境を前提としない |
| -fno-builtin | 標準関数の組み込み扱いを無効化 |
| -msmall-data-limit=0 | small data領域の利用を抑制 |
| -mno-relax | リンカの命令緩和を抑制 |
| -nostdlib | 標準ライブラリや標準起動コードをリンクしない |
| -T linker.ld | 独自リンカスクリプトを使用 |

`.RECIPEPREFIX` はコマンド行の先頭を `>` にするGNU Makeの機能。macOS標準の古いMakeでは使えない場合がある。その場合はHomebrewのGNU Makeを導入し `gmake` を使うか、通常のタブに変更する。

```text
start.S + main.c + linker.ld
          ↓ GCC / assembler / linker
      ichigoos.elf（シンボル・配置情報あり）
          ↓ objcopy
      ichigoos.bin（書き込み用の生バイナリ）
```

## 6. ビルドと確認

```bash
cd ~/ichigojam-doom/ichigoos
make
ls -lh build/
xxd -l 64 build/ichigoos.bin
riscv64-elf-objdump -d build/ichigoos.elf
```

再ビルドは `make clean` の後に `make`。

## 7. 現在の課題と今後のロードマップ

- [ ] 最小カーネルのビルド・実機検証
- [ ] UART送受信・クロック設定
- [ ] .data / .bss 初期化
- [ ] 例外・割り込み・タイマー
- [ ] メモリ管理・シェル
- [ ] キーボード・映像・SPI TFT
- [ ] SDカード・ファイルシステム
- [ ] アプリケーション実行機構
- [ ] DOOM移植・省メモリ化

書き込み前に純正ファームウェアのバックアップサイズ（131072バイト）と2回の読み出し結果の一致を確認する。復元可能性、UARTピン配線、クロック、起動条件は未検証。現時点のコードは学習用の最小構成で、実機動作を保証するものではない。DOOMの動作にはRAM・Flash容量という大きな課題がある。

## 8. 重要用語

| 用語 | 意味 |
|---|---|
| ベアメタル | OSに依存しない実行環境 |
| カーネル | OSの中核 |
| MMIO | メモリアドレスを通じた周辺機器操作 |
| CSR | CPU制御・状態レジスタ |
| ポーリング | 状態を繰り返し確認する方式 |
| リンカ | コードやデータを結合して配置するツール |
| ABI | 関数呼び出しやデータ表現などのバイナリ規約 |
