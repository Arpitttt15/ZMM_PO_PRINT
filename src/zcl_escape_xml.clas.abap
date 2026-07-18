CLASS zcl_escape_xml DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC .

  PUBLIC SECTION.
    " Change 'METHODS' to 'CLASS-METHODS' to make it static
    CLASS-METHODS escape_xml
      IMPORTING
        iv_in         TYPE any
      RETURNING
        VALUE(rv_out) TYPE string.
  PROTECTED SECTION.
  PRIVATE SECTION.
ENDCLASS.



CLASS ZCL_ESCAPE_XML IMPLEMENTATION.


  METHOD escape_xml.
    " iv_in TYPE any
    DATA: lv_nbsp TYPE c,
          lv_hex  TYPE x LENGTH 2 VALUE 'A000'.

    FIELD-SYMBOLS: <fs_nbsp> TYPE any.

    " This string expression handles the conversion of numbers, dates, etc.
    rv_out = |{ iv_in }|.
    CONDENSE rv_out. " Optional: removes leading/trailing spaces

    IF rv_out IS INITIAL.
      RETURN.
    ENDIF.

    " 1. Clean up hidden characters that break XML parsers
    ASSIGN lv_hex TO <fs_nbsp> CASTING TYPE c.
    lv_nbsp = <fs_nbsp>.
    REPLACE ALL OCCURRENCES OF lv_nbsp IN rv_out WITH ' '.

    " 2. Standard XML Escaping
    " Note: '&' must be first to avoid double-escaping later replacements
    REPLACE ALL OCCURRENCES OF '&' IN rv_out WITH '&amp;'.
    REPLACE ALL OCCURRENCES OF '<' IN rv_out WITH '&lt;'.
    REPLACE ALL OCCURRENCES OF '>' IN rv_out WITH '&gt;'.
    REPLACE ALL OCCURRENCES OF '®' IN rv_out WITH '&#174;'.
    REPLACE ALL OCCURRENCES OF '’' IN rv_out WITH '&#8217;'.
    REPLACE ALL OCCURRENCES OF '–' IN rv_out WITH '&#8211;'.
    REPLACE ALL OCCURRENCES OF '°' IN rv_out WITH '&#176;'.
    REPLACE ALL OCCURRENCES OF '•' IN rv_out WITH '&#8226;'.
     REPLACE ALL OCCURRENCES OF '¼' IN rv_out WITH '&#188;'.
    REPLACE ALL OCCURRENCES OF '½' IN rv_out WITH '&#189;'.
    REPLACE ALL OCCURRENCES OF '¾' IN rv_out WITH '&#190;'.

  ENDMETHOD.
ENDCLASS.
