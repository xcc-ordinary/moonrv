/* 4x4 integer matrix multiply demo, freestanding RV32/RV64 C (gcc -O2, no libc).
 * Computes C = A * B and prints the sum of all C elements as a checksum.
 * Exercises .data initializers, nested loops, multiply and array indexing.
 * Build:
 *   riscv64-unknown-elf-gcc -march=rv32imac -mabi=ilp32 -nostdlib -static \
 *     -ffreestanding -O2 -Wl,-e,_start -o matmul-rv32 matmul.c
 *   riscv64-unknown-elf-gcc -march=rv64imac -mabi=lp64  -nostdlib -static \
 *     -ffreestanding -O2 -Wl,-e,_start -o matmul-rv64 matmul.c
 */
typedef unsigned long ulong;
static long sys6(long n,long a,long b,long c,long d,long e,long f){
  register long a0 asm("a0")=a; register long a1 asm("a1")=b;
  register long a2 asm("a2")=c; register long a3 asm("a3")=d;
  register long a4 asm("a4")=e; register long a5 asm("a5")=f;
  register long a7 asm("a7")=n;
  asm volatile("ecall":"+r"(a0):"r"(a1),"r"(a2),"r"(a3),"r"(a4),"r"(a5),"r"(a7):"memory");
  return a0;
}
static void puts_(const char*s){ long n=0; while(s[n])n++; sys6(64,1,(long)s,n,0,0,0); }
static char* utoa(ulong v,char*end){ *--end='\n'; if(v==0)*--end='0'; while(v>0){*--end=(char)('0'+(v%10)); v/=10;} return end; }
static int A[4][4]={{1,2,3,4},{5,6,7,8},{9,10,11,12},{13,14,15,16}};
static int B[4][4]={{2,0,1,3},{1,2,0,1},{3,1,2,0},{0,3,1,2}};
static int C[4][4];
void _start(void){
  for(int i=0;i<4;i++)
    for(int j=0;j<4;j++){
      int s=0;
      for(int k=0;k<4;k++) s+=A[i][k]*B[k][j];
      C[i][j]=s;
    }
  ulong sum=0;
  for(int i=0;i<4;i++) for(int j=0;j<4;j++) sum+=(ulong)C[i][j];
  char buf[40]; char* s=utoa(sum,buf+40);
  puts_("matmul checksum="); puts_(s);
  sys6(93,0,0,0,0,0,0);
  for(;;){}
}