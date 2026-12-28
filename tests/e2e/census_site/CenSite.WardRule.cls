/// The second namespace's routing: everything to its one receiver.
Class CenSite.WardRule Extends Ens.Rule.Definition
{
Parameter RuleAssistClass = "EnsLib.HL7.MsgRouter.RuleAssist";
XData RuleDefinition [ XMLNamespace = "http://www.intersystems.com/rule" ]
{
<ruleDefinition alias="" context="EnsLib.HL7.MsgRouter.RoutingEngine" production="CenSite.WardProduction">
<ruleSet name="" effectiveBegin="" effectiveEnd="">
<rule name="out"><when condition="1"><send transform="" target="Ward Out"/><return/></when></rule>
</ruleSet>
</ruleDefinition>
}
}
