@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Consumption View for Purchase Order'
@Metadata.allowExtensions: true
@UI.headerInfo:{
    typeName: 'Purchase Order',
    typeNamePlural: 'Purchase Order',
    title:{ type: #STANDARD, value: 'PurchaseOrder' } }
define root view entity ZC_PUR_ORDER
  provider contract transactional_query
  as projection on ZI_PUR_ORDER
{

      @UI.facet: [{ id : 'PurchaseOrder',
        purpose: #STANDARD,
        type: #IDENTIFICATION_REFERENCE,
        label: 'Purchase Order',
        position: 10 }]
      @UI.lineItem:       [{ position: 10, label: 'Purchase Order' },{ type: #FOR_ACTION , dataAction: 'ZPRINT', label: 'Generate Print'}]
      @UI.identification: [{ position: 10, label: 'Purchase Order' }]
      @UI.selectionField: [{ position: 10 }]

  key PurchaseOrder,

      @UI.lineItem:       [{ position: 20, label: 'Purchase Order Date' }]
      @UI.identification: [{ position: 20, label: 'Purchase Order Date' }]
      @UI.selectionField: [{ position: 20 }]
      PurchaseOrderDate,
      
      @UI.selectionField: [{ position: 30 }]
      CompanyCode,
      base64_3,
      m_ind
}
