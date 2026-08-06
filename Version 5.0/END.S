* Make sure we didn't overwrite ProDOS memory areas

          LST ON
END       EQU *-1
          ERR *-1/$9A00  ;force error if out of memory
          LST RTN
