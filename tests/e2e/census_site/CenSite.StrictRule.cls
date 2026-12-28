/// The strict router's routing, by sending application: STRICT goes on to the live receiver, STRICTQ is dropped by a rule that
/// returns, and anything else matches no rule. The router's own validation comes before all three.
Class CenSite.StrictRule Extends Ens.Rule.Definition
{
Parameter RuleAssistClass = "EnsLib.HL7.MsgRouter.RuleAssist";
XData RuleDefinition [ XMLNamespace = "http://www.intersystems.com/rule" ]
{
<ruleDefinition alias="" context="EnsLib.HL7.MsgRouter.RoutingEngine" production="CenSite.Production">
<ruleSet name="" effectiveBegin="" effectiveEnd="">
<rule name="quiet"><when condition="Document.{MSH:SendingApplication}=&quot;STRICTQ&quot;"><return/></when></rule>
<rule name="out"><when condition="Document.{MSH:SendingApplication}=&quot;STRICT&quot;"><send transform="" target="Cen Out"/><return/></when></rule>
</ruleSet>
</ruleDefinition>
}
}
