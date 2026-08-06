* Make sure external doesn't overwrite driver area

          LST ON
                         ;up to $84FF only
END2      EQU *-1
          LST OFF
          ERR *-1/$8500  ;force error if out of memory
