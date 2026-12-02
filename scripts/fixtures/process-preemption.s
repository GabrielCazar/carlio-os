.global _start
.text
_start:
    lea child_to_parent(%rip), %rdi
    call make_pipe
    lea parent_to_child(%rip), %rdi
    call make_pipe
    movl $41, private_word(%rip)
    mov $57, %eax                   # fork(), both tasks pinned to this CPU
    syscall
    test %rax, %rax
    js failed
    jz child

    mov %rax, %r12
    mov child_to_parent(%rip), %edi
    call observe_peer
    cmpl $41, private_word(%rip)    # child's write stayed in its own CR3
    jne failed
    mov parent_to_child+4(%rip), %edi
    call announce
    mov $61, %eax                   # wait4, only after both tasks ran
    mov %r12, %rdi
    lea status(%rip), %rsi
    xor %edx, %edx
    xor %r10d, %r10d
    syscall
    cmp %r12, %rax
    jne failed
    cmpl $0, status(%rip)
    jne failed
    mov $1, %eax
    mov $1, %edi
    lea passed(%rip), %rsi
    mov $(passed_end - passed), %edx
    syscall
    jmp success

child:
    cmpl $41, private_word(%rip)
    jne failed
    movl $82, private_word(%rip)
    mov child_to_parent+4(%rip), %edi
    call announce
    mov parent_to_child(%rip), %edi
    call observe_peer
    cmpl $82, private_word(%rip)
    jne failed
success:
    xor %edi, %edi
    jmp exit

make_pipe:
    mov $293, %eax                  # pipe2(O_NONBLOCK)
    mov $0x800, %esi
    syscall
    test %rax, %rax
    jne failed
    ret

announce:
    mov $1, %eax
    lea marker(%rip), %rsi
    mov $1, %edx
    syscall
    cmp $1, %rax
    jne failed
    ret

observe_peer:
    lea received(%rip), %rsi
    mov $1, %edx
retry:
    xor %eax, %eax                  # nonblocking read cannot yield the CPU
    syscall
    cmp $-11, %rax
    jne read_complete
    pause
    jmp retry
read_complete:
    cmp $1, %rax
    jne failed
    cmpb $1, received(%rip)
    jne failed
    ret

failed:
    mov $1, %edi
exit:
    mov $60, %eax
    syscall
    ud2

.section .rodata
marker: .byte 1
passed: .ascii "SMP CPL3: preempcao por timer entre dois CR3 verificada\r\n"
passed_end:
.bss
.align 8
child_to_parent: .skip 8
parent_to_child: .skip 8
private_word: .skip 4
status: .skip 4
received: .skip 1
