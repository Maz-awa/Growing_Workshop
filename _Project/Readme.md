
# 方法调用

## 对象池

- Get示例:

`NormalRaft raft = PoolManager.instance.Get<NormalRaft>(RaftManager.instance.normalRaft, gridRoot, new Vector2(x, y));`

传入（预制体，父对象Root，坐标）

`public RaftBase Get(ERaftType type, Node parent = null, Vector2? position = null)`
传入（ERaftType，父对象Root,坐标）

---

- Return

`PoolManager.instance.Return(raft);`

传入需要回收的物体

---

- ReturnLater

`PoolManager.instance.ReturnLater(effect, 2f);`

传入（物体，延迟时间）








