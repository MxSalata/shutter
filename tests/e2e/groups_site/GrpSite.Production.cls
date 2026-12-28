/// The rig's namespace for refusals that share a cause. Lab Out sends orders to a made-up laboratory (receiver.py) that answers on the
/// connection, and ADT to Lab its registrations. Fed Out's laboratory takes each message with a transport accept, and its application
/// answers on a feed of its own at Lab ACK In; the process on that feed, Lab Answers, is added once Shutter is connected, since its class
/// comes with that. An operation gives a message up fifteen seconds after its receiver stopped listening.
Class GrpSite.Production Extends Ens.Production
{

XData ProductionDefinition
{
<Production Name="GrpSite.Production" TestingEnabled="false" LogGeneralTraceEvents="false">
  <ActorPoolSize>1</ActorPoolSize>
  <Item Name="Orders In" ClassName="EnsLib.HL7.Service.TCPService" PoolSize="1" Enabled="true">
    <Setting Target="Adapter" Name="Port">7811</Setting>
    <Setting Target="Host" Name="MessageSchemaCategory">2.5.1</Setting>
    <Setting Target="Host" Name="TargetConfigNames">Lab Out</Setting>
  </Item>
  <Item Name="ADT In" ClassName="EnsLib.HL7.Service.TCPService" PoolSize="1" Enabled="true">
    <Setting Target="Adapter" Name="Port">7812</Setting>
    <Setting Target="Host" Name="MessageSchemaCategory">2.5.1</Setting>
    <Setting Target="Host" Name="TargetConfigNames">ADT to Lab</Setting>
  </Item>
  <Item Name="Fed In" ClassName="EnsLib.HL7.Service.TCPService" PoolSize="1" Enabled="true">
    <Setting Target="Adapter" Name="Port">7814</Setting>
    <Setting Target="Host" Name="MessageSchemaCategory">2.5.1</Setting>
    <Setting Target="Host" Name="TargetConfigNames">Fed Out</Setting>
  </Item>
  <Item Name="Lab ACK In" ClassName="EnsLib.HL7.Service.TCPService" PoolSize="1" Enabled="true">
    <Setting Target="Adapter" Name="Port">7813</Setting>
    <Setting Target="Host" Name="IgnoreInboundAck">0</Setting>
    <Setting Target="Host" Name="AckMode">Never</Setting>
    <Setting Target="Host" Name="TargetConfigNames">Lab Answers</Setting>
  </Item>
  <Item Name="Lab Out" ClassName="EnsLib.HL7.Operation.TCPOperation" PoolSize="1" Enabled="true">
    <Setting Target="Adapter" Name="IPAddress">127.0.0.1</Setting>
    <Setting Target="Adapter" Name="Port">7911</Setting>
    <Setting Target="Host" Name="AlertOnError">1</Setting>
    <Setting Target="Host" Name="FailureTimeout">15</Setting>
  </Item>
  <Item Name="ADT to Lab" ClassName="EnsLib.HL7.Operation.TCPOperation" PoolSize="1" Enabled="true">
    <Setting Target="Adapter" Name="IPAddress">127.0.0.1</Setting>
    <Setting Target="Adapter" Name="Port">7912</Setting>
    <Setting Target="Host" Name="AlertOnError">1</Setting>
    <Setting Target="Host" Name="FailureTimeout">15</Setting>
  </Item>
  <Item Name="Fed Out" ClassName="EnsLib.HL7.Operation.TCPOperation" PoolSize="1" Enabled="true">
    <Setting Target="Adapter" Name="IPAddress">127.0.0.1</Setting>
    <Setting Target="Adapter" Name="Port">7913</Setting>
    <Setting Target="Host" Name="AlertOnError">1</Setting>
    <Setting Target="Host" Name="FailureTimeout">15</Setting>
  </Item>
  <Item Name="Ens.Alert" ClassName="V11Rig.AlertLog" PoolSize="1" Enabled="true">
  </Item>
</Production>
}

}
