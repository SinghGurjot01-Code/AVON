/* AVON v1.7.0 — Reference Memory Map for TI/Luminary LM3S6965EVB (ARM Cortex-M3)
 * Note: AVON's built-in elf_arm_writer emits this exact layout directly with zero external ld.
 */
MEMORY
{
  FLASH (rx)  : ORIGIN = 0x00000000, LENGTH = 256K
  SRAM  (rwx) : ORIGIN = 0x20000000, LENGTH = 64K
}

ENTRY(Reset_Handler)

SECTIONS
{
  .vectors 0x00000000 : {
    LONG(0x20010000);            /* Initial MSP (top of 64 KB SRAM) */
    LONG(Reset_Handler | 1);     /* Reset vector (Thumb bit set) */
    /* Entries 2..15 point to Default_Handler | 1 */
  } > FLASH

  .text 0x00000040 : {
    *(.text*)
  } > FLASH

  .rodata : ALIGN(4) {
    *(.rodata*)
  } > FLASH

  .bss 0x20000000 (NOLOAD) : {
    *(.bss*)
  } > SRAM
}
