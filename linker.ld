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
