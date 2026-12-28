/// The census rig's namespace: an HL7 feed with a real receiver, two dead ones and a second router. A stock router validates
/// unless its setting is emptied, as the first one's is here, so what is refused is refused by the second. Nothing of Shutter's
/// is in it until onboarding.
Class CenSite.Production Extends Ens.Production
{
XData ProductionDefinition
{
<Production Name="CenSite.Production" TestingEnabled="false" LogGeneralTraceEvents="false">
  <ActorPoolSize>1</ActorPoolSize>
  <Item Name="Cen In" ClassName="EnsLib.HL7.Service.TCPService" PoolSize="1" Enabled="true">
    <Setting Target="Adapter" Name="Port">7401</Setting>
    <Setting Target="Host" Name="MessageSchemaCategory">2.5.1</Setting>
    <Setting Target="Host" Name="TargetConfigNames">Cen Router</Setting>
  </Item>
  <Item Name="Cen Router" ClassName="EnsLib.HL7.MsgRouter.RoutingEngine" PoolSize="1" Enabled="true">
    <Setting Target="Host" Name="Validation"></Setting>
    <Setting Target="Host" Name="BusinessRuleName">CenSite.Rule</Setting>
  </Item>
  <Item Name="Cen Strict" ClassName="EnsLib.HL7.MsgRouter.RoutingEngine" PoolSize="1" Enabled="true">
    <Setting Target="Host" Name="BusinessRuleName">CenSite.StrictRule</Setting>
  </Item>
  <Item Name="Cen Hand" ClassName="CenSite.Hand" PoolSize="0" Enabled="true"/>
  <Item Name="Cen Two Sends" ClassName="CenSite.TwoSends" PoolSize="1" Enabled="true"/>
  <Item Name="Cen Out" ClassName="EnsLib.HL7.Operation.TCPOperation" PoolSize="1" Enabled="true">
    <Setting Target="Adapter" Name="IPAddress">127.0.0.1</Setting>
    <Setting Target="Adapter" Name="Port">7411</Setting>
    <Setting Target="Host" Name="AlertOnError">1</Setting>
    <Setting Target="Host" Name="FailureTimeout">0</Setting>
    <Setting Target="Host" Name="ReplyCodeActions">:?R=F,:?E=F,:~=S,:?A=C,:*=S,:I?=W,:T?=C</Setting>
  </Item>
  <Item Name="Cen Two" ClassName="EnsLib.HL7.Operation.TCPOperation" PoolSize="1" Enabled="true">
    <Setting Target="Adapter" Name="IPAddress">127.0.0.1</Setting>
    <Setting Target="Adapter" Name="Port">7412</Setting>
    <Setting Target="Host" Name="AlertOnError">1</Setting>
    <Setting Target="Host" Name="FailureTimeout">0</Setting>
  </Item>
  <Item Name="Cen Three" ClassName="EnsLib.HL7.Operation.TCPOperation" PoolSize="1" Enabled="true">
    <Setting Target="Adapter" Name="IPAddress">127.0.0.1</Setting>
    <Setting Target="Adapter" Name="Port">7413</Setting>
    <Setting Target="Host" Name="AlertOnError">0</Setting>
    <Setting Target="Host" Name="FailureTimeout">0</Setting>
  </Item>
</Production>
}
}
