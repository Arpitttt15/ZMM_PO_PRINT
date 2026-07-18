CLASS zcl_pur_order DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC .

  PUBLIC SECTION.

    METHODS get_pdf_64
      IMPORTING
        VALUE(io_purchaseorder) TYPE i_purchaseorderapi01-purchaseorder
      RETURNING
        VALUE(pdf_64)           TYPE string.

    CLASS-METHODS sanitize_text
      IMPORTING iv_text        TYPE string
      RETURNING VALUE(rv_text) TYPE string.

    METHODS num2words
      IMPORTING
        iv_num          TYPE string
        iv_major        TYPE string
        iv_minor        TYPE string
        iv_top_call     TYPE abap_bool DEFAULT abap_true
      RETURNING
        VALUE(rv_words) TYPE string.

    METHODS escape_xml
      IMPORTING
        iv_in         TYPE any
      RETURNING
        VALUE(rv_out) TYPE string.

  PRIVATE SECTION.

    METHODS build_xml
      IMPORTING
        VALUE(io_purchaseorder) TYPE i_purchaseorderapi01-purchaseorder
      RETURNING
        VALUE(rv_xml)           TYPE string.

ENDCLASS.



CLASS ZCL_PUR_ORDER IMPLEMENTATION.


  METHOD get_pdf_64.

    DATA(lv_xml) = build_xml(
                      io_purchaseorder = io_purchaseorder ).

    SELECT SINGLE
    companycode
    FROM i_purchaseorderapi01
    WHERE purchaseorder = @io_purchaseorder
    INTO @DATA(lv_cc).

    DATA: lv_template TYPE string.

    CASE lv_cc.
      WHEN '1000'.
        lv_template = 'ZMM_PO/ZMM_PO'.
      WHEN '2000'.
        lv_template = 'MDR_PO/MDR_PO'.
      WHEN OTHERS.
        lv_template = 'ZMM_PO/ZMM_PO'. " default fallback
    ENDCASE.

    CALL METHOD zadobe_call=>getpdf
      EXPORTING
        template = lv_template
        xmldata  = lv_xml
      RECEIVING
        result   = DATA(lv_result).

    IF lv_result IS NOT INITIAL.
      pdf_64 = lv_result.
    ENDIF.

  ENDMETHOD.


  METHOD build_xml.

    CONSTANTS lc_nl TYPE string VALUE cl_abap_char_utilities=>newline.

    DATA: ls_po TYPE i_purchaseorderapi01.

    SELECT SINGLE
        purchaseorder,
        purchaseorderdate,
        supplier,
        paymentterms,
        incotermsclassification,
        incotermstransferlocation,
        companycode,
        purchaseordertype
    FROM i_purchaseorderapi01
    WHERE purchaseorder = @io_purchaseorder
    INTO CORRESPONDING FIELDS OF @ls_po.

    SELECT textobjecttype,
           plainlongtext
    FROM i_purchaseordernotetp_2
    WHERE purchaseorder = @io_purchaseorder
      AND language      = @sy-langu
      AND textobjecttype IN ('F01','F02','F03','F06','F16','F24')
    INTO TABLE @DATA(lt_hdr_notes).

    DATA: lv_remark TYPE string,
          lv_amdt   TYPE string,
          lv_afd    TYPE string,
          lv_spmd   TYPE string,
          lv_quo    TYPE string,
          lv_tnc    TYPE string.

    LOOP AT lt_hdr_notes INTO DATA(ls_notes).

      CASE ls_notes-textobjecttype.

        WHEN 'F01'.
          lv_remark = ls_notes-plainlongtext.

        WHEN 'F02'.
          lv_amdt = ls_notes-plainlongtext.

        WHEN 'F03'.
          lv_afd = ls_notes-plainlongtext.

        WHEN 'F06'.
          lv_spmd = ls_notes-plainlongtext.

        WHEN 'F16'.
          lv_quo = ls_notes-plainlongtext.

        WHEN 'F24'.
          lv_tnc = ls_notes-plainlongtext.

      ENDCASE.

    ENDLOOP.

    DATA(lv_supl) = |{ ls_po-supplier ALPHA = OUT }|.
    DATA(lv_podate) = |{ ls_po-purchaseorderdate+6(2) }.{ ls_po-purchaseorderdate+4(2) }.{ ls_po-purchaseorderdate+0(4) }|.

    DATA lv_sr TYPE i.
    DATA lv_amount TYPE p DECIMALS 2.
    DATA lv_items TYPE string.

    DATA: lv_total       TYPE p DECIMALS 2,
          lv_discount    TYPE p DECIMALS 2,
          lv_subtotal    TYPE p DECIMALS 2,
          lv_frt_tax     TYPE p DECIMALS 2,
          lv_pnf         TYPE p DECIMALS 2,
          lv_pck         TYPE p DECIMALS 2,
          lv_cour        TYPE p DECIMALS 2,
          lv_cgst        TYPE p DECIMALS 2,
          lv_sgst        TYPE p DECIMALS 2,
          lv_igst        TYPE p DECIMALS 2,
          lv_tcs         TYPE p DECIMALS 2,
          lv_tax         TYPE p DECIMALS 2,
          lv_tot_tax     TYPE p DECIMALS 2,
          lv_roundoff    TYPE p DECIMALS 2,
          lv_final_total TYPE p DECIMALS 2,
          lv_inv_words   TYPE string.

    DATA: lv_tcs_rt  TYPE p DECIMALS 2.

    SELECT
        a~purchaseorderitem,
        a~material,
        a~plant,
        a~orderquantity,
        a~purchaseorderquantityunit,
        a~netpriceamount,
        a~documentcurrency,
        a~taxcode,
        a~purchaseorderitemtext,
        a~br_ncm,
        a~netamount,
        b~consumptiontaxctrlcode,
        c~productdescription,
        d~plainlongtext AS itemnote,
        e~conditionrateamount   " ✅ Added

    FROM i_purchaseorderitemapi01 AS a

    LEFT JOIN i_productplantbasic AS b
      ON b~product = a~material
     AND b~plant   = a~plant

    LEFT JOIN i_productdescription AS c
      ON c~product = a~material
     AND c~language = @sy-langu

    LEFT JOIN i_purchaseorderitemnotetp_2 AS d
      ON d~purchaseorder     = a~purchaseorder
     AND d~purchaseorderitem = a~purchaseorderitem
     AND d~language          = @sy-langu
     AND d~textobjecttype    = 'F03'

    LEFT JOIN i_purordpricingelementtp_2 AS e   " ✅ NEW JOIN
      ON e~purchaseorder     = a~purchaseorder
     AND e~purchaseorderitem = a~purchaseorderitem
     AND ( e~conditiontype     = 'PMP0'           " ✅ filter
     OR  e~conditiontype     = 'PPR0' )
     AND e~conditionrateamount IS NOT INITIAL

    WHERE a~purchaseorder = @io_purchaseorder
    AND ( a~purchasingdocumentdeletioncode IS INITIAL
       OR a~purchasingdocumentdeletioncode <> 'L' )

    INTO TABLE @DATA(lt_item).

    SORT lt_item BY purchaseorderitem.

    IF lt_item IS NOT INITIAL.
      SELECT
        purchaseorderitem,
        conditiontype,
        conditionamount
      FROM i_purorditmpricingelementapi01
      WHERE purchaseorder = @io_purchaseorder
      INTO TABLE @DATA(lt_pricing).
    ENDIF.

    IF ls_po-paymentterms IS NOT INITIAL.

      SELECT SINGLE paymenttermsname
        FROM i_paymenttermstext
        WHERE paymentterms = @ls_po-paymentterms
          AND language     = @sy-langu
        INTO @DATA(lv_payterms_text).

    ENDIF.

    DATA(lv_prc_bss) =  |{ ls_po-incotermsclassification } { ls_po-incotermstransferlocation }|.

    SELECT SINGLE
    taxnumber3
    FROM i_supplier
    WHERE supplier = @ls_po-supplier
    INTO @DATA(lv_gst).

    DATA: lv_addressid TYPE ad_addrnum,
          lv_bp        TYPE i_plant-businessplace,
          lv_gstino    TYPE string.

    DATA(ls_first_item) = VALUE #( lt_item[ 1 ] OPTIONAL ).

    IF sy-subrc = 0.

      SELECT SINGLE addressid,
        businessplace
        FROM i_plant
        WHERE plant = @ls_first_item-plant
        INTO (@lv_addressid,
              @lv_bp).

      SELECT SINGLE * FROM                    "#EC CI_ALL_FIELDS_NEEDED
      i_businessplace
      WHERE businessplace = @lv_bp
      INTO @DATA(lv_gstin).

      lv_gstino = lv_gstin-in_gstidentificationnumber.

    ENDIF.

    DATA: ls_address TYPE i_address_2.

    IF lv_addressid IS NOT INITIAL.
      SELECT SINGLE
             organizationname2,
             streetname,
             streetprefixname1,
             streetprefixname2,
             cityname,
             postalcode,
             region,
             country
        FROM i_address_2
        WITH PRIVILEGED ACCESS
        WHERE addressid = @lv_addressid
        INTO CORRESPONDING FIELDS OF @ls_address.
    ENDIF.

    SELECT SINGLE regionname
      FROM i_regiontext
      WHERE country  = @ls_address-country
        AND region   = @ls_address-region
        AND language = @sy-langu
      INTO @DATA(lv_region_text).

    SELECT SINGLE countryname
      FROM i_countrytext
      WHERE country  = @ls_address-country
        AND language = @sy-langu
      INTO @DATA(lv_country_text).


    SELECT SINGLE phoneareacodesubscribernumber
      FROM i_addressphonenumber_2
      WITH PRIVILEGED ACCESS
      WHERE addressid = @lv_addressid
      INTO @DATA(lv_phone).

    SELECT SINGLE faxareacodesubscribernumber
      FROM i_addressfaxnumber_2
      WITH PRIVILEGED ACCESS
      WHERE addressid = @lv_addressid
      INTO @DATA(lv_fax).

    DATA: lv_street TYPE string.

    lv_street = |{ ls_address-streetname } { ls_address-streetprefixname1 } { ls_address-streetprefixname2 }|.

    DATA: lv_plant_address TYPE string.

    lv_plant_address =
      |{ ls_address-organizationname2 }\n{ lv_street }\n{ ls_address-cityname } - { ls_address-postalcode }, { lv_region_text }, { lv_country_text }|.

    CONDENSE lv_plant_address.

    DATA: lv_sup_addrid TYPE ad_addrnum.

    SELECT SINGLE
      addressid
      FROM i_supplier
      WHERE supplier = @ls_po-supplier
      INTO @lv_sup_addrid.

    DATA ls_sup_address TYPE i_address_2.

    IF lv_sup_addrid IS NOT INITIAL.

      SELECT SINGLE
             organizationname1,
             streetname,
             streetprefixname1,
             streetprefixname2,
             cityname,
             postalcode,
             region,
             country
        FROM i_address_2
        WITH PRIVILEGED ACCESS
        WHERE addressid = @lv_sup_addrid
        INTO CORRESPONDING FIELDS OF @ls_sup_address.

    ENDIF.

    SELECT SINGLE regionname
      FROM i_regiontext
      WHERE country  = @ls_sup_address-country
        AND region   = @ls_sup_address-region
        AND language = @sy-langu
      INTO @DATA(lv_sup_region_text).

    SELECT SINGLE countryname
      FROM i_countrytext
      WHERE country  = @ls_sup_address-country
        AND language = @sy-langu
      INTO @DATA(lv_sup_country_text).

    DATA lv_sup_street TYPE string.

    lv_sup_street = |{ ls_sup_address-streetname }{ lc_nl }{ ls_sup_address-streetprefixname1 } { ls_sup_address-streetprefixname2 }|.

    DATA: lv_supplier_address TYPE string.

    lv_supplier_address =
      |{ ls_sup_address-organizationname1 }\n{ lv_sup_street }\n{ ls_sup_address-cityname } - { ls_sup_address-postalcode }{ lc_nl }{ lv_sup_region_text }, { lv_sup_country_text }{ lc_nl }GSTIN No: { lv_gst } |.

    CONDENSE lv_supplier_address.

    SELECT SINGLE
    addressid,
    companycodename
    FROM i_companycode
    WHERE companycode = @ls_po-companycode
    INTO @DATA(lv_porg_addrid).

    DATA: ls_porg_address TYPE i_address_2.

    SELECT SINGLE
    streetname,
    cityname,
    postalcode
    FROM i_address_2
    WITH PRIVILEGED ACCESS
    WHERE addressid = @lv_porg_addrid-addressid
    INTO CORRESPONDING FIELDS OF @ls_porg_address.

    SELECT SINGLE phoneareacodesubscribernumber
     FROM i_addressphonenumber_2
     WITH PRIVILEGED ACCESS
     WHERE addressid = @lv_porg_addrid-addressid
     INTO @DATA(lv_cc_phone).

    SELECT SINGLE faxareacodesubscribernumber
      FROM i_addressfaxnumber_2
      WITH PRIVILEGED ACCESS
      WHERE addressid = @lv_porg_addrid-addressid
      INTO @DATA(lv_cc_fax).

    DATA(lv_ftr_addr) = |{ ls_address-organizationname2 }, { ls_porg_address-streetname }, { ls_porg_address-cityname } - { ls_porg_address-postalcode }.|.

    DATA(lv_ftr_no) = |{ lv_cc_phone }, { lv_cc_fax }|.

    DATA: lv_cosg TYPE string.

    lv_cosg =
      |{ ls_address-organizationname2 }\n{ lv_street }\n{ ls_address-cityname } - { ls_address-postalcode }\n{ lv_region_text }, { lv_country_text }|.

    SELECT SINGLE *
    FROM zi_gst_jsdn_off
    WHERE plant = @ls_first_item-plant
    INTO @DATA(ls_off).

    DATA : lv_po_name TYPE string.    "For Dynamic PO Header Text

    IF ls_po-purchaseordertype EQ 'SMPM'.
      lv_po_name = 'SERVICE / WORK ORDER'.
    ELSE.
      lv_po_name = 'PURCHASE ORDER'.
    ENDIF.

    DATA(lv_header) =
   |<form1>| &&
   |  <master>| &&
   |    <HeaderTitle>| &&
   |       <TelNo>{ zcl_escape_xml=>escape_xml( lv_phone ) }</TelNo>| &&
   |      <Fax>{ zcl_escape_xml=>escape_xml( lv_fax ) }</Fax>| &&
   |      <sls_org_add>{ zcl_escape_xml=>escape_xml( lv_plant_address ) }</sls_org_add>| &&
   |    </HeaderTitle>| &&
   |    <PurchaseOrd>| &&
   |    <po_name>{ zcl_escape_xml=>escape_xml( lv_po_name ) }</po_name>| &&
   |    </PurchaseOrd>| &&
   |    <SupplierInfo>| &&
   |      <Information>| &&
   |        <po_no>{  zcl_escape_xml=>escape_xml( ls_po-purchaseorder ) }</po_no>| &&
   |        <po_dt>{  zcl_escape_xml=>escape_xml( lv_podate ) }</po_dt>| &&
   |        <suppl>{  zcl_escape_xml=>escape_xml( lv_supl ) }</suppl>| &&
   |        <qtn_no>{ zcl_escape_xml=>escape_xml( lv_quo ) }</qtn_no>| &&
   |        <amdt_no>{ zcl_escape_xml=>escape_xml( lv_amdt ) }</amdt_no>| &&
   |      </Information>| &&
   |      <Supplier>| &&
   |        <supp_add>{ zcl_escape_xml=>escape_xml( lv_supplier_address ) }</supp_add>| &&
   |        <cosg_addr>{ zcl_escape_xml=>escape_xml( lv_cosg ) }</cosg_addr>| &&
   |      </Supplier>| &&
   |    </SupplierInfo>| &&
   |    <Attention/>| &&
   |    <Tables>| &&
   |      <Table1>| &&
   |        <HeaderRow/>|.

    CLEAR: lv_total, lv_discount, lv_roundoff.

    TYPES: BEGIN OF ty_tax_summary,
             rate TYPE p LENGTH 10 DECIMALS 2,
             cgst TYPE p LENGTH 16 DECIMALS 2,
             sgst TYPE p LENGTH 16 DECIMALS 2,
             igst TYPE p LENGTH 16 DECIMALS 2,
           END OF ty_tax_summary.

    DATA: lt_tax_summary TYPE STANDARD TABLE OF ty_tax_summary,
          ls_tax_summary TYPE ty_tax_summary.

    LOOP AT lt_item INTO DATA(ls_item).

      lv_sr += 1.

      CLEAR lv_amount.
      lv_amount = ls_item-orderquantity * ls_item-conditionrateamount.
      lv_total += lv_amount.

      " 🔥 Get tax rates for this item
      SELECT taxcode,
             conditionrateratio,
             conditionrateratiounit,
             vatconditiontype
        FROM i_taxcoderate
        WHERE taxcode = @ls_item-taxcode
          AND cndnrecordvalidityenddate >= @sy-datum
        INTO TABLE @DATA(lt_tax_item).

      " 🔥 Base amount for tax
      DATA(lv_base_amt) = ls_item-netamount.

      LOOP AT lt_tax_item INTO DATA(ls_tax).

        DATA(lv_rate) = ls_tax-conditionrateratio.

        " 🔥 Find existing rate row
        READ TABLE lt_tax_summary INTO ls_tax_summary
          WITH KEY rate = lv_rate.

        IF sy-subrc <> 0.
          CLEAR ls_tax_summary.
          ls_tax_summary-rate = lv_rate.
          APPEND ls_tax_summary TO lt_tax_summary.
          READ TABLE lt_tax_summary INTO ls_tax_summary
            WITH KEY rate = lv_rate.
        ENDIF.

        CASE ls_tax-vatconditiontype.

          WHEN 'JICG'.
            ls_tax_summary-cgst += lv_base_amt * lv_rate / 100.

          WHEN 'JISG'.
            ls_tax_summary-sgst += lv_base_amt * lv_rate / 100.

          WHEN 'JIIG'.
            ls_tax_summary-igst += lv_base_amt * lv_rate / 100.

          WHEN 'JITC'.

            IF lv_tcs_rt IS INITIAL.
              lv_tcs_rt = lv_rate.
            ENDIF. " store only rate

        ENDCASE.

        MODIFY lt_tax_summary FROM ls_tax_summary INDEX sy-tabix.

      ENDLOOP.

      LOOP AT lt_pricing INTO DATA(ls_pr)
       WHERE purchaseorderitem = ls_item-purchaseorderitem.

        CASE ls_pr-conditiontype.

          WHEN 'Z000'.
            lv_discount += ls_pr-conditionamount.

          WHEN 'ZGTO'.
            lv_roundoff += ls_pr-conditionamount.

          WHEN 'ZFR1'.
            lv_frt_tax  += ls_pr-conditionamount.

          WHEN 'ZPKP'.
            lv_pnf      += ls_pr-conditionamount.

          WHEN 'ZPCK'.
            lv_pck      += ls_pr-conditionamount.

          WHEN 'FVA1'.
            lv_cour     += ls_pr-conditionamount.

        ENDCASE.

      ENDLOOP.

      lv_items &&=
       |        <Row1>| &&
       |          <srno>{ lv_sr }</srno>| &&
       |          <item>{ zcl_escape_xml=>escape_xml( ls_item-material ) }</item>| &&
       |          <hsn>{  zcl_escape_xml=>escape_xml( ls_item-br_ncm ) }</hsn>| &&
       |          <desc>{ zcl_escape_xml=>escape_xml( ls_item-purchaseorderitemtext ) }</desc>| &&
       |          <qty>{ zcl_escape_xml=>escape_xml( |{ ls_item-orderquantity }| ) }</qty>| &&
       |          <uom>{ zcl_escape_xml=>escape_xml( ls_item-purchaseorderquantityunit ) }</uom>| &&
       |          <price>{  zcl_escape_xml=>escape_xml( |{ ls_item-conditionrateamount  DECIMALS = 2 }| ) }</price>| &&
       |          <amt>{ zcl_escape_xml=>escape_xml( |{ lv_amount } { ls_item-documentcurrency }| ) }</amt>| &&
       |        </Row1>|.

    ENDLOOP.

    CLEAR: lv_cgst, lv_sgst, lv_igst.

    LOOP AT lt_tax_summary INTO ls_tax_summary.

      lv_cgst += ls_tax_summary-cgst.
      lv_sgst += ls_tax_summary-sgst.
      lv_igst += ls_tax_summary-igst.

    ENDLOOP.

    SORT lt_tax_summary BY rate.

    IF lv_igst > 0.
      CLEAR: lv_cgst, lv_sgst.
    ENDIF.

    lv_subtotal = lv_total - lv_discount.

    lv_tax = lv_cgst + lv_sgst + lv_igst.

    lv_tcs = ( lv_subtotal + lv_tax ) * lv_tcs_rt / 100.

    lv_tot_tax = lv_tax + lv_tcs.

    lv_final_total = lv_subtotal + lv_tot_tax + lv_roundoff  + lv_frt_tax + lv_pck + lv_pnf + lv_cour.

    lv_inv_words = num2words(
             iv_num   = |{ lv_final_total }|
             iv_major = 'RUPEES'
             iv_minor = 'PAISE'
           ).

    DATA(lv_note) = VALUE string( ).

    LOOP AT lt_item INTO DATA(ls_note) WHERE itemnote IS NOT INITIAL.
      lv_note = ls_note-itemnote.
      EXIT. " stop at first found note
    ENDLOOP.

    REPLACE ALL OCCURRENCES OF '@' IN lv_note
      WITH cl_abap_char_utilities=>newline.

    REPLACE ALL OCCURRENCES OF '@' IN lv_tnc
      WITH cl_abap_char_utilities=>newline.

    DATA(lv_tax_xml) = ``.

    LOOP AT lt_tax_summary INTO ls_tax_summary.

      " CGST row
      IF ls_tax_summary-cgst > 0.
        lv_tax_xml &&=
          |<Row>| &&
          |<tax_type>CGST</tax_type>| &&
          |<rate>{ zcl_escape_xml=>escape_xml( |{ ls_tax_summary-rate }% :| ) }</rate>| &&
          |<amount>{ zcl_escape_xml=>escape_xml( |{ ls_tax_summary-cgst }| ) }</amount>| &&
          |</Row>|.
      ENDIF.

      " SGST row
      IF ls_tax_summary-sgst > 0.
        lv_tax_xml &&=
          |<Row>| &&
          |<tax_type>SGST</tax_type>| &&
          |<rate>{ zcl_escape_xml=>escape_xml( |{ ls_tax_summary-rate }% :| ) }</rate>| &&
          |<amount>{ zcl_escape_xml=>escape_xml( |{ ls_tax_summary-sgst }| ) }</amount>| &&
          |</Row>|.
      ENDIF.

      " IGST row
      IF ls_tax_summary-igst > 0.
        lv_tax_xml &&=
          |<Row>| &&
          |<tax_type>IGST</tax_type>| &&
          |<rate>{ zcl_escape_xml=>escape_xml( |{ ls_tax_summary-rate }% :| ) }</rate>| &&
          |<amount>{ zcl_escape_xml=>escape_xml( |{ ls_tax_summary-igst }| ) }</amount>| &&
          |</Row>|.
      ENDIF.

    ENDLOOP.

    DATA(lv_footer) =
     |      </Table1>| &&
     |    </Tables>| &&
     |    <SUBFORMS>| &&
     |      <ItemDetails>| &&
     |        <itm_dtls>{ zcl_escape_xml=>escape_xml( lv_note ) }</itm_dtls>| &&
     |      </ItemDetails>| &&
     |      <Calc>| &&
     |        <total>{ zcl_escape_xml=>escape_xml( |{ lv_total }| ) }</total>| &&
     |        <disct>{ lv_discount  }</disct>| &&
     |        <subtot>{ lv_subtotal  }</subtot>| &&
     |        <fin_amt>{ lv_final_total  }</fin_amt>| &&
     |        <tot_tax>{ lv_tot_tax  }</tot_tax>| &&
     |        <roff>{ lv_roundoff  }</roff>| &&
     |        <frt_tx>{ lv_frt_tax }</frt_tx>| &&
     |        <pnf>{ lv_pnf }</pnf>| &&
     |        <pck>{ lv_pck }</pck>| &&
     |        <GST>| &&
     |          <gst_tab>| &&
     |             { lv_tax_xml }| &&
     |          </gst_tab>| &&
     |        </GST>| &&
     |        <tcs>{ lv_tcs }</tcs>| &&
     |        <tcs_rt>{ lv_tcs_rt }</tcs_rt>| &&
     |        <cour>{ lv_cour }</cour>| &&
     |      </Calc>| &&
     |      <EXCISEGSTdetails>| &&
     |        <gstno>{ zcl_escape_xml=>escape_xml( ls_off-gstno ) }</gstno>| &&
     |        <division>{ zcl_escape_xml=>escape_xml( ls_off-division ) }</division>| &&
     |        <ppob>{ zcl_escape_xml=>escape_xml( ls_off-ppob ) }</ppob>| &&
     |        <zone>{ zcl_escape_xml=>escape_xml( ls_off-statezone ) }</zone>| &&
     |        <comm>{ zcl_escape_xml=>escape_xml( ls_off-commissionerate ) }</comm>| &&
     |        <exc_rng>{ zcl_escape_xml=>escape_xml( ls_off-range ) }</exc_rng>| &&
     |        <charge>{ zcl_escape_xml=>escape_xml( ls_off-charge ) }</charge>| &&
     |      </EXCISEGSTdetails>| &&
     |      <Payment>| &&
     |        <payterms>{ zcl_escape_xml=>escape_xml( lv_payterms_text ) }</payterms>| &&
     |        <shp_md>{ zcl_escape_xml=>escape_xml( lv_spmd ) }</shp_md>| &&
     |        <prc_bss>{ zcl_escape_xml=>escape_xml( lv_prc_bss ) }</prc_bss>| &&
     |        <agst_frm>{ zcl_escape_xml=>escape_xml( lv_afd ) }</agst_frm>| &&
     |      </Payment>| &&
     |    </SUBFORMS>| &&
     |  <footer>| &&
     |    <Sign/>| &&
     |    <Remark>| &&
     |      <rmks>{ zcl_escape_xml=>escape_xml( lv_remark ) }</rmks>| &&
     |    </Remark>| &&
     |    <Amount>| &&
     |      <amt_wrds>{ zcl_escape_xml=>escape_xml( lv_inv_words ) }</amt_wrds>| &&
     |    </Amount>| &&
     |  </footer>| &&
     |  </master>| &&
     |<tnc>{  zcl_escape_xml=>escape_xml( lv_tnc ) }</tnc>| &&
     |  <state>{ zcl_escape_xml=>escape_xml( ls_address-cityname ) }</state>| &&
     |  <slsorg_ftr>{ zcl_escape_xml=>escape_xml( lv_ftr_addr ) }</slsorg_ftr>| &&
     |  <ftr_no>{ zcl_escape_xml=>escape_xml( lv_ftr_no ) }</ftr_no>| &&
     |</form1>|.

    rv_xml = |{ lv_header }{ lv_items }{ lv_footer }|.

  ENDMETHOD.


  METHOD num2words.

    TYPES: BEGIN OF ty_map,
             num  TYPE i,
             word TYPE string,
           END OF ty_map.

    DATA: lt_map TYPE STANDARD TABLE OF ty_map,
          ls_map TYPE ty_map.

    DATA: lv_int  TYPE i,
          lv_dec  TYPE i,
          lv_inp1 TYPE string,
          lv_inp2 TYPE string.

    DATA: lv_result TYPE string,
          lv_decres TYPE string.

    IF iv_num IS INITIAL.
      RETURN.
    ENDIF.

    lt_map = VALUE #(
      ( num = 0  word = 'Zero' )
      ( num = 1  word = 'One' )
      ( num = 2  word = 'Two' )
      ( num = 3  word = 'Three' )
      ( num = 4  word = 'Four' )
      ( num = 5  word = 'Five' )
      ( num = 6  word = 'Six' )
      ( num = 7  word = 'Seven' )
      ( num = 8  word = 'Eight' )
      ( num = 9  word = 'Nine' )
      ( num = 10 word = 'Ten' )
      ( num = 11 word = 'Eleven' )
      ( num = 12 word = 'Twelve' )
      ( num = 13 word = 'Thirteen' )
      ( num = 14 word = 'Fourteen' )
      ( num = 15 word = 'Fifteen' )
      ( num = 16 word = 'Sixteen' )
      ( num = 17 word = 'Seventeen' )
      ( num = 18 word = 'Eighteen' )
      ( num = 19 word = 'Nineteen' )
      ( num = 20 word = 'Twenty' )
      ( num = 30 word = 'Thirty' )
      ( num = 40 word = 'Forty' )
      ( num = 50 word = 'Fifty' )
      ( num = 60 word = 'Sixty' )
      ( num = 70 word = 'Seventy' )
      ( num = 80 word = 'Eighty' )
      ( num = 90 word = 'Ninety' )
    ).

    SPLIT iv_num AT '.' INTO lv_inp1 lv_inp2.
    lv_int = lv_inp1.
    IF lv_inp2 IS NOT INITIAL.
      lv_dec = lv_inp2.
    ENDIF.

    " ---- INTEGER PART ----
    IF lv_int < 20.
      READ TABLE lt_map INTO ls_map WITH KEY num = lv_int.
      lv_result = ls_map-word.

    ELSEIF lv_int < 100.
      READ TABLE lt_map INTO ls_map WITH KEY num = ( lv_int DIV 10 ) * 10.
      lv_result = ls_map-word.
      IF lv_int MOD 10 > 0.
        READ TABLE lt_map INTO ls_map WITH KEY num = lv_int MOD 10.
        lv_result = |{ lv_result } { ls_map-word }|.
      ENDIF.

    ELSEIF lv_int < 1000.
      lv_result =
        num2words( iv_num = |{ lv_int DIV 100 }|
                   iv_major = iv_major
                   iv_minor = iv_minor
                   iv_top_call = abap_false )
        && ' Hundred'.

      IF lv_int MOD 100 > 0.
        lv_result = |{ lv_result } |
          && num2words( iv_num = |{ lv_int MOD 100 }|
                        iv_major = iv_major
                        iv_minor = iv_minor
                        iv_top_call = abap_false ).
      ENDIF.

    ELSEIF lv_int < 100000.
      lv_result =
        num2words( iv_num = |{ lv_int DIV 1000 }|
                   iv_major = iv_major
                   iv_minor = iv_minor
                   iv_top_call = abap_false )
        && ' Thousand'.

      IF lv_int MOD 1000 > 0.
        lv_result = |{ lv_result } |
          && num2words( iv_num = |{ lv_int MOD 1000 }|
                        iv_major = iv_major
                        iv_minor = iv_minor
                        iv_top_call = abap_false ).
      ENDIF.

    ELSE.
      lv_result =
        num2words( iv_num = |{ lv_int DIV 100000 }|
                   iv_major = iv_major
                   iv_minor = iv_minor
                   iv_top_call = abap_false )
        && ' Lakh'.

      IF lv_int MOD 100000 > 0.
        lv_result = |{ lv_result } |
          && num2words( iv_num = |{ lv_int MOD 100000 }|
                        iv_major = iv_major
                        iv_minor = iv_minor
                        iv_top_call = abap_false ).
      ENDIF.
    ENDIF.

    " ---- APPEND CURRENCY ONLY ONCE ----
    rv_words = lv_result.

    IF iv_top_call = abap_true.
      IF lv_dec > 0.
        lv_decres =
          num2words(
            iv_num      = |{ lv_dec }|
            iv_major    = iv_major
            iv_minor    = iv_minor
            iv_top_call = abap_false
          ).
        rv_words = |{ rv_words } { iv_major } AND { lv_decres } { iv_minor } ONLY|.
      ELSE.
        rv_words = |{ rv_words } { iv_major } ONLY|.
      ENDIF.
    ENDIF.

    CONDENSE rv_words.
    TRANSLATE rv_words TO UPPER CASE.

  ENDMETHOD.


  METHOD sanitize_text.

    CONSTANTS c_nbsp TYPE string VALUE ' '.  " ← NBSP pasted here

    rv_text = iv_text.

    REPLACE ALL OCCURRENCES OF c_nbsp IN rv_text WITH space.

    rv_text = escape(
                val    = rv_text
                format = cl_abap_format=>e_xml_text ).

    REPLACE ALL OCCURRENCES OF '&#160;' IN rv_text WITH space.

    REPLACE ALL OCCURRENCES OF cl_abap_char_utilities=>cr_lf
      IN rv_text WITH space.
    REPLACE ALL OCCURRENCES OF cl_abap_char_utilities=>newline
      IN rv_text WITH space.

    CONDENSE rv_text.

  ENDMETHOD.


  METHOD escape_xml.

    rv_out = |{ iv_in }|.   " explicit conversion to STRING

    IF rv_out IS INITIAL.
      RETURN.
    ENDIF.

    " Better way: Remove known bad hex codes
    REPLACE ALL OCCURRENCES OF cl_abap_char_utilities=>horizontal_tab IN rv_out WITH ' '.

    " Replace must be done in order to avoid double-escaping
    REPLACE ALL OCCURRENCES OF '&' IN rv_out WITH '&amp;'.
    REPLACE ALL OCCURRENCES OF '<' IN rv_out WITH '&lt;'.
    REPLACE ALL OCCURRENCES OF '>' IN rv_out WITH '&gt;'.
    REPLACE ALL OCCURRENCES OF '®' IN rv_out WITH '&#174;'.
    REPLACE ALL OCCURRENCES OF '–' IN rv_out WITH '&#8211;'.
    REPLACE ALL OCCURRENCES OF '’' IN rv_out WITH '&#8217;'.

  ENDMETHOD.
ENDCLASS.
