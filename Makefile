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
