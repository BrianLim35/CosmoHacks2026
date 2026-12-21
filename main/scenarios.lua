-- Fictional planning assumptions. These are not measured event frequencies.
local S={}
S.events={
  {id="shift",title="Shift runs late",min=1,max=3,description="A campus shift runs over or needs a short handover before you can leave."},
  {id="deadline",title="Deadline pileup",min=2,max=4,description="Two course deadlines land close together; you need another focused work block."},
  {id="travel",title="Travel delay",min=1,max=2,description="A delayed commute or missed connection uses one or two hours you had kept flexible."},
  {id="errand",title="Unexpected errand",min=1,max=2,description="A necessary errand and its travel use part of a flexible afternoon."},
  {id="team",title="Group task follow-up",min=1,max=2,description="A required group task needs one extra planning or revision session."},
}
return S
