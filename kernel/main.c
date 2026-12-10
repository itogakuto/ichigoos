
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
	USART_CTL0 = (1 << 13) | (1<< 3);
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
	print("IchigoOS v0.1\r\n");
	print("Booting...\r\n");
	print("Kernel initialized.\r\n");
	print("Hello, IchigoOS!\r\n");

	while (1) {
		__asm__ volatile("nop");
	}
}
