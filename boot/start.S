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
