@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Interface View for Purchase Order'
@Metadata.allowExtensions: true
define root view entity ZI_PUR_ORDER
  as select from    I_PurchaseOrderAPI01 as a
    left outer join ztb_po               as b on a.PurchaseOrder = b.purchaseorder
{
  key a.PurchaseOrder,
      a.PurchaseOrderDate,
      a.CompanyCode,
      b.base64_3,
      b.m_ind

}
