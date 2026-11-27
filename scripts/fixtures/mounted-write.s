.pushsection .rodata
.global mounted_write_start, mounted_write_end
mounted_write_start:
    mov eax, 107                 # geteuid
    syscall
    mov r12d, eax
    mov eax, 257                 # openat(AT_FDCWD, path, O_RDWR|O_APPEND)
    mov edi, -100
    lea rsi, [rip + .Lpath]
    mov edx, 0x402
    syscall
    test r12d, r12d
    jz .Lroot
    cmp rax, -13                 # EACCES
    jne .Lfailed
    jmp .Lsuccess
.Lroot:
    test rax, rax
    js .Lfailed
    mov ebx, eax
    mov edi, ebx
    xor esi, esi
    mov edx, 1
    mov eax, 1                   # write(fd, NULL, 1)
    syscall
    cmp rax, -14                 # EFAULT
    jne .Lfailed
    mov edi, ebx
    lea rsi, [rip + .Lpayload]
    mov edx, 6
    mov eax, 1                   # append
    syscall
    cmp rax, 6
    jne .Lfailed
    mov edi, ebx
    mov eax, 74                  # fsync
    syscall
    test rax, rax
    jne .Lfailed
    mov edi, ebx
    xor esi, esi
    mov edx, 2
    mov eax, 8                   # lseek(fd, 0, SEEK_END)
    syscall
    cmp rax, 11
    jne .Lfailed
    mov edi, ebx
    xor esi, esi
    xor edx, edx
    mov eax, 8                   # lseek(fd, 0, SEEK_SET)
    syscall
    test rax, rax
    jne .Lfailed
    sub rsp, 16
    mov edi, ebx
    mov rsi, rsp
    mov edx, 11
    xor eax, eax                 # read
    syscall
    cmp rax, 11
    jne .Lfailed
    lea rsi, [rip + .Lexpected]
    mov rdi, rsp
    mov ecx, 11
    repe cmpsb
    jne .Lfailed
    mov edi, ebx
    mov eax, 3                   # close
    syscall
    test rax, rax
    jne .Lfailed
.Lsuccess:
    xor edi, edi
    jmp .Lexit
.Lfailed:
    mov edi, 1
.Lexit:
    mov eax, 60                  # exit
    syscall
    ud2
.Lpath:
    .asciz "/mnt/cpl3.txt"
.Lexpected:
    .ascii "base:"
.Lpayload:
    .ascii "userfs"
mounted_write_end:
.popsection
