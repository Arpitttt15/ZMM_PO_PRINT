@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'GST Jurisdictional Office Interface'
@Metadata.allowExtensions: true
define root view entity ZI_GST_JSDN_OFF
  as select from ztb_gst_jsdn_off
{
  key plant           as Plant,
      gstno           as Gstno,
      statezone       as Statezone,
      commissionerate as Commissionerate,
      division        as Division,
      range           as Range,
      charge          as Charge,
      ppob            as Ppob
}
